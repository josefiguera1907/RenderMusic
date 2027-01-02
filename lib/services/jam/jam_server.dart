import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'jam_protocol.dart';
import 'jam_socket.dart';

typedef JamRequestHandler = void Function(JamMember member, JamMessage message);

/// One guest connection as seen by the host. On a LAN Jam it wraps a WebSocket
/// accepted here; through the relay it is one of the virtual connections
/// multiplexed over the host's single connection to it.
abstract class JamPeer {
  Stream<String> get messages;
  void send(String data);
  Future<void> close();
}

class _SocketPeer implements JamPeer {
  final WebSocket _socket;

  _SocketPeer(this._socket);

  @override
  Stream<String> get messages =>
      _socket.where((event) => event is String).cast<String>();

  @override
  void send(String data) => _socket.add(data);

  @override
  Future<void> close() => _socket.close();
}

/// A guest reached through the relay. Frames to it are tagged with its id and
/// frames from it arrive already tagged by the relay.
class _RelayPeer implements JamPeer {
  final String id;
  final void Function(String id, String data) _send;
  final void Function(String id) _close;
  final _messages = StreamController<String>();

  _RelayPeer(this.id, this._send, this._close);

  @override
  Stream<String> get messages => _messages.stream;

  @override
  void send(String data) => _send(id, data);

  @override
  Future<void> close() async => _close(id);

  /// The relay reported this guest gone: end its incoming stream.
  void gone() {
    if (!_messages.isClosed) _messages.close();
  }

  void receive(String data) {
    if (!_messages.isClosed) _messages.add(data);
  }
}

class JamServer {
  /// [token] reclaims an existing relay room instead of creating a new one: a
  /// host that reloads the page comes back with the token it saved.
  JamServer({
    required this.hostName,
    required this.serverHash,
    String? token,
  }) : token = token ?? _randomToken();

  static const int maxMembers = 8;

  /// Attempts to get back to the relay after losing it. Their backoff adds up
  /// to about 30s, the time the relay keeps a room while its host is gone.
  static const int relayRetries = 5;
  static const Duration _relayTimeout = Duration(seconds: 10);

  final String hostName;
  final String serverHash;
  final String token;
  final Map<String, JamPeer> _peers = {};
  final Map<String, _RelayPeer> _relayPeers = {};
  final Map<String, JamMember> _members = {};
  final Map<String, String> _clientIds = {};

  HttpServer? _http;
  JamSocket? _relay;
  String? _relayUrl;
  bool _stopped = false;
  int _relayAttempts = 0;
  Timer? _relayRetry;

  JamState state = JamState.empty;
  JamRequestHandler? onRequest;
  void Function()? onMembersChanged;

  /// The relay could not be reached again after [relayRetries] attempts.
  void Function()? onRelayLost;

  int get port => _http?.port ?? 0;
  bool get isRunning => _http != null || _relay != null;

  /// Base WebSocket URL of the relay this server was started with, if any.
  String? get relayUrl => _relayUrl;
  String get hostId => 'host';
  List<JamMember> get members => [
    JamMember(id: hostId, name: hostName, host: true),
    ..._members.values,
  ];
  int get guestCount => _members.length;

  static String _randomToken() {
    final random = Random.secure();
    final bytes = List<int>.generate(18, (_) => random.nextInt(256));
    return base64Url.encode(bytes).replaceAll('=', '');
  }

  /// LAN mode: listens on a random port of this machine; guests connect to it
  /// directly, so they have to be able to reach this computer.
  Future<void> start() async {
    if (isRunning) return;
    _stopped = false;
    _resetState();
    _http = await HttpServer.bind(InternetAddress.anyIPv4, 0);
    _http!.listen(_handleRequest);
  }

  /// Internet mode: claims a room on the relay at [relayUrl] and reaches the
  /// guests through it, so nobody has to be reachable from the outside. Works
  /// in the browser too, since the host only opens an outgoing connection.
  Future<void> startRelay(String relayUrl) async {
    if (isRunning) return;
    _relayUrl = relayUrl;
    _stopped = false;
    _resetState();
    if (!await _connectRelay()) {
      _stopped = true;
      _relayRetry?.cancel();
      _relayUrl = null;
      throw const JamSocketException('Could not reach the Jam relay');
    }
  }

  void _resetState() {
    state = JamState(
      revision: state.revision,
      hostId: hostId,
      members: members,
      queue: state.queue,
      currentIndex: state.currentIndex,
      positionMs: state.positionMs,
      playing: state.playing,
      hostTimeMs: state.hostTimeMs,
      everyoneControls: state.everyoneControls,
      serverHash: serverHash,
    );
  }

  Future<void> stop() async {
    _stopped = true;
    _relayRetry?.cancel();
    broadcast(const JamMessage(JamMessage.ended));
    final relay = _relay;
    _relay = null;
    if (relay != null) {
      try {
        relay.add(jsonEncode({'t': '_end'}));
      } catch (_) {}
      await relay.close();
    }
    for (final peer in List.of(_peers.values)) {
      await peer.close();
    }
    _peers.clear();
    _relayPeers.clear();
    _members.clear();
    _clientIds.clear();
    await _http?.close(force: true);
    _http = null;
    _relayUrl = null;
  }

  void broadcast(JamMessage message, {String? except}) {
    final data = message.encode();
    if (_relay != null) {
      _relaySend(data, except: except);
      return;
    }
    for (final entry in _peers.entries) {
      if (entry.key == except) continue;
      try {
        entry.value.send(data);
      } catch (_) {}
    }
  }

  void kick(String memberId) {
    final peer = _peers[memberId];
    peer?.send(const JamMessage(JamMessage.kicked).encode());
    peer?.close();
    _removeMember(memberId);
  }

  void _removeMember(String id) {
    _peers.remove(id);
    _relayPeers.remove(id);
    if (_members.remove(id) != null) {
      _clientIds.removeWhere((_, value) => value == id);
      onMembersChanged?.call();
    }
  }

  // ------------------------------------------------------------------ LAN

  Future<void> _handleRequest(HttpRequest request) async {
    if (request.uri.path != '/jam') {
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
      return;
    }
    if (request.uri.queryParameters['t'] != token) {
      request.response.statusCode = HttpStatus.forbidden;
      await request.response.close();
      return;
    }
    if (guestCount >= maxMembers) {
      request.response.statusCode = HttpStatus.serviceUnavailable;
      await request.response.close();
      return;
    }
    final socket = await WebSocketTransformer.upgrade(request);
    unawaited(_accept(_SocketPeer(socket)));
  }

  // ---------------------------------------------------------------- relay

  Future<bool> _connectRelay() async {
    final url = _relayUrl;
    if (url == null || _stopped) return false;
    JamSocket socket;
    try {
      socket = await connectJamSocket(
        JamLink.hostUrl(url, token, maxGuests: maxMembers),
      ).timeout(_relayTimeout);
    } catch (_) {
      _retryRelay();
      return false;
    }
    if (_stopped) {
      await socket.close();
      return false;
    }
    _relay = socket;
    _relayAttempts = 0;
    socket.textMessages.listen(
      _onRelayFrame,
      onDone: _relayLost,
      onError: (_) => _relayLost(),
      cancelOnError: true,
    );
    onMembersChanged?.call();
    return true;
  }

  /// The relay went away. The relay keeps the room and its guests for a while,
  /// so getting back in time restores the Jam without anyone rejoining.
  void _relayLost() {
    if (_relay == null) return;
    _relay = null;
    for (final peer in List.of(_relayPeers.values)) {
      peer.gone();
    }
    onMembersChanged?.call();
    _retryRelay();
  }

  void _retryRelay() {
    if (_stopped || _relay != null) return;
    if (_relayAttempts >= relayRetries) {
      _stopped = true;
      onRelayLost?.call();
      return;
    }
    _relayRetry?.cancel();
    _relayRetry = Timer(
      Duration(seconds: 1 << _relayAttempts.clamp(0, 4)),
      () {
        _relayAttempts++;
        unawaited(_connectRelay());
      },
    );
  }

  void _onRelayFrame(String raw) {
    final dynamic decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      return;
    }
    if (decoded is! Map<String, dynamic>) return;
    final frame = decoded;
    // `_id` names the relay connection; the app's own `cid` is a guest id.
    final cid = frame['_id'] ?? frame['_from'];
    if (cid is! String || cid.isEmpty) return;
    final type = frame['t'];
    switch (type) {
      case '_open':
        _relayPeers.remove(cid)?.gone();
        final peer = _RelayPeer(cid, _sendToRelay, _closeRelayPeer);
        _relayPeers[cid] = peer;
        unawaited(_accept(peer, relayId: cid));
      case '_close':
        _relayPeers.remove(cid)?.gone();
      default:
        if (type is! String || type.startsWith('_')) return;
        frame.remove('_from');
        _relayPeers[cid]?.receive(jsonEncode(frame));
    }
  }

  void _sendToRelay(String cid, String data) => _relaySend(data, to: cid);

  void _closeRelayPeer(String cid) {
    final socket = _relay;
    if (socket != null) {
      try {
        socket.add(jsonEncode({'t': '_close', '_id': cid}));
      } catch (_) {}
    }
    _relayPeers[cid]?.gone();
  }

  void _relaySend(String data, {String? to, String? except}) {
    final socket = _relay;
    if (socket == null) return;
    final dynamic decoded;
    try {
      decoded = jsonDecode(data);
    } on FormatException {
      return;
    }
    if (decoded is! Map<String, dynamic>) return;
    final frame = decoded;
    if (to != null) frame['_to'] = to;
    if (except != null) frame['_except'] = except;
    try {
      socket.add(jsonEncode(frame));
    } catch (_) {}
  }

  // --------------------------------------------------------------- common

  Future<void> _accept(JamPeer peer, {String? relayId}) async {
    final hello = Completer<JamMessage?>();
    var id = relayId ?? '';
    var registered = false;
    peer.messages.listen(
      (raw) {
        JamMessage message;
        try {
          message = JamMessage.parse(raw);
        } catch (_) {
          if (!hello.isCompleted) hello.complete(null);
          return;
        }
        if (!hello.isCompleted) {
          hello.complete(message);
          return;
        }
        if (!registered) return;
        if (message.type == JamMessage.ping) {
          peer.send(
            JamMessage(JamMessage.pong, {
              't0': message.payload['t0'],
              't1': DateTime.now().millisecondsSinceEpoch,
            }).encode(),
          );
          return;
        }
        if (message.type == JamMessage.leave) {
          peer.close();
          return;
        }
        onRequest?.call(_members[id] ?? JamMember(id: id, name: ''), message);
      },
      onDone: () {
        if (!hello.isCompleted) hello.complete(null);
        if (registered) _removeMember(id);
      },
      onError: (Object _) {
        if (!hello.isCompleted) hello.complete(null);
        if (registered) _removeMember(id);
      },
      cancelOnError: true,
    );

    final greeting = await hello.future.timeout(
      const Duration(seconds: 8),
      onTimeout: () => null,
    );
    if (greeting == null || greeting.type != JamMessage.hello) {
      await peer.close();
      return;
    }
    final name = ((greeting.payload['name'] as String?) ?? '').trim();
    final server = greeting.payload['server'] as String? ?? '';
    if (name.isEmpty) {
      await peer.close();
      return;
    }
    if (server != serverHash) {
      peer.send(
        JamMessage(JamMessage.error, {'message': 'different-server'}).encode(),
      );
      await peer.close();
      return;
    }
    final clientId = greeting.payload['cid'] as String? ?? '';
    final existing = clientId.isEmpty ? null : _clientIds[clientId];
    if (existing != null && existing != relayId) {
      await _peers[existing]?.close();
      _peers.remove(existing);
    }
    // Through the relay the id is the one the relay tags the frames with.
    id = relayId ?? existing ?? _newId();
    if (clientId.isNotEmpty) _clientIds[clientId] = id;
    final member = JamMember(id: id, name: name);
    _peers[id] = peer;
    _members[id] = member;
    registered = true;
    onMembersChanged?.call();
    peer.send(
      JamMessage(JamMessage.welcome, {
        'you': id,
        'state': state.toJson(),
      }).encode(),
    );
    broadcast(JamMessage(JamMessage.state, {'state': state.toJson()}));
  }

  int _counter = 0;
  String _newId() => 'm${++_counter}';
}
