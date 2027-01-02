// Jam relay: a dumb WebSocket router that lets RenderMusic users host and join
// Jams from anywhere, including from a browser on an HTTPS page.
//
// The host keeps all the room logic (members, permissions, sync). The relay only
// moves frames between the host and its guests:
//
//   GET /jam?room=ROOM&host=1&max=8   the host claims ROOM
//   GET /jam?room=ROOM                a guest joins ROOM
//
// Frames are JSON text. Fields starting with `_` belong to the relay and never
// reach a guest:
//   relay  -> host : {"t":"_open","_id":ID}     a guest connected
//                      {"t":"_close","_id":ID}    a guest went away
//                      {...guest frame, "_from":ID}
//   host   -> relay: {"t":"_close","_id":ID}    kick a guest
//                      {"t":"_end"}              close the room
//                      {...frame, "_to":ID}      to one guest
//                      {...frame, "_except":ID}  to everyone but ID
//   relay  -> guest: host frames stripped of `_` fields, or
//                      {"t":"error","message":"no-host" | "room-full" | ...}
//
// The first frame a guest sends ("hello") is kept so it can be replayed when the
// host reconnects: guests then stay in the room through a host network blip.
// Rooms live in memory only. The room token is the only secret: whoever holds it
// can be the host, exactly like a direct (LAN) Jam.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

class JamRelay {
  JamRelay({
    this.maxGuests = 16,
    this.grace = const Duration(seconds: 30),
    this.maxFrameBytes = 1 << 20,
    this.maxRooms = 1000,
  });

  /// Guests a room accepts unless its host asks for fewer.
  final int maxGuests;

  /// How long a room keeps its guests while its host is gone, so a host that
  /// reconnects after a network failure resumes with everybody still inside.
  final Duration grace;

  /// Frames above this size are dropped; a Jam state is a few KB.
  final int maxFrameBytes;

  final int maxRooms;

  static final RegExp _roomPattern = RegExp(r'^[A-Za-z0-9_-]{8,64}$');
  static const Duration _idlePing = Duration(seconds: 20);

  final _rooms = <String, _Room>{};
  HttpServer? _http;

  int get port => _http?.port ?? 0;
  bool get isRunning => _http != null;
  int get roomCount => _rooms.length;

  Future<void> start({Object address = '0.0.0.0', int port = 0}) async {
    if (_http != null) return;
    _http = await HttpServer.bind(
      address is InternetAddress
          ? address
          : InternetAddress(address.toString()),
      port,
    );
    _http!.listen(_handle);
  }

  /// Closes every room. Hosts and guests all reconnect on their own, so this is
  /// what a redeploy of the relay looks like to the apps.
  Future<void> stop() async {
    for (final room in _rooms.values.toList()) {
      room.end();
    }
    await _http?.close(force: true);
    _http = null;
  }

  /// Makes the host of [room] disappear the way the relay would see a host that
  /// lost its network. For tests of the reconnect path.
  void dropHost(String room) {
    final target = _rooms[room];
    if (target == null) return;
    final socket = target.host;
    target.host = null;
    socket?.close();
    target.hostLost(socket);
  }

  Future<void> _handle(HttpRequest request) async {
    try {
      if (request.uri.path == '/healthz') {
        request.response
          ..headers.contentType = ContentType.text
          ..write('ok');
        await request.response.close();
        return;
      }
      if (request.uri.path != '/jam') {
        request.response.statusCode = HttpStatus.notFound;
        await request.response.close();
        return;
      }
      if (!_isUpgrade(request)) {
        request.response.statusCode = HttpStatus.upgradeRequired;
        await request.response.close();
        return;
      }
      // Upgrade first so a rejected client gets the reason as a frame.
      final socket = await WebSocketTransformer.upgrade(request);
      socket.pingInterval = _idlePing;
      final query = request.uri.queryParameters;
      final room = query['room'] ?? '';
      if (!_roomPattern.hasMatch(room)) {
        _reject(socket, 'bad-room');
      } else if (query['host'] == '1') {
        if (!_rooms.containsKey(room) && _rooms.length >= maxRooms) {
          _reject(socket, 'busy');
        } else {
          _attachHost(
            room,
            socket,
            (int.tryParse(query['max'] ?? '') ?? maxGuests).clamp(1, 64),
          );
        }
      } else {
        _attachGuest(room, socket);
      }
    } catch (_) {
      // A client that left mid-handshake is not worth a log line.
    }
  }

  // ------------------------------------------------------------------ guest

  void _attachGuest(String name, WebSocket socket) {
    final room = _rooms[name];
    final host = room?.host;
    if (room == null || host == null) {
      _reject(socket, 'no-host');
      return;
    }
    if (room.guests.length >= room.maxGuests) {
      _reject(socket, 'room-full');
      return;
    }
    final cid = 'm${++room.counter}';
    room.guests[cid] = socket;
    _tell(host, {'t': '_open', '_id': cid});
    socket.listen(
      (raw) => _onGuestFrame(room, cid, raw),
      onDone: () => _guestGone(room, cid, socket),
      onError: (_) => _guestGone(room, cid, socket),
      cancelOnError: true,
    );
  }

  void _onGuestFrame(_Room room, String cid, dynamic raw) {
    if (raw is! String || raw.length > maxFrameBytes) return;
    final frame = _parse(raw);
    if (frame == null || !_isAppFrame(frame)) return;
    frame.removeWhere((key, _) => key.startsWith('_'));
    frame['_from'] = cid;
    final data = jsonEncode(frame);
    room.hello.putIfAbsent(cid, () => data);
    _tell(room.host, data);
  }

  void _guestGone(_Room room, String cid, WebSocket socket) {
    // A newer connection may have taken the slot; only the current one counts.
    if (room.guests[cid] != socket) return;
    room.guests.remove(cid);
    room.hello.remove(cid);
    _tell(room.host, {'t': '_close', '_id': cid});
  }

  // ------------------------------------------------------------------- host

  void _attachHost(String name, WebSocket socket, int max) {
    final room = _rooms[name] ??= _Room(name, this);
    room.graceTimer?.cancel();
    room.graceTimer = null;
    room.maxGuests = max;
    // Whoever presents the token is the host; a returning host takes over.
    final previous = room.host;
    room.host = socket;
    previous?.close();
    socket.listen(
      (raw) => _onHostFrame(room, socket, raw),
      onDone: () => _hostGone(room, socket),
      onError: (_) => _hostGone(room, socket),
      cancelOnError: true,
    );
    // Guests that waited through a reconnect are introduced again.
    for (final cid in room.guests.keys.toList()) {
      _tell(socket, {'t': '_open', '_id': cid});
      _tell(socket, room.hello[cid]);
    }
  }

  void _onHostFrame(_Room room, WebSocket socket, dynamic raw) {
    // Only the current host speaks for the room: a replaced or dropped one
    // may still have frames in flight.
    if (room.host != socket) return;
    if (raw is! String || raw.length > maxFrameBytes) return;
    final frame = _parse(raw);
    if (frame == null) return;
    final to = frame.remove('_to');
    final except = frame.remove('_except');
    switch (frame['t']) {
      case '_close':
        final id = frame['_id'];
        if (id is String) room.guests[id]?.close();
      case '_end':
        // The host already told its guests; the relay only closes the room.
        room.end();
      default:
        if (!_isAppFrame(frame)) return;
        frame.removeWhere((key, _) => key.startsWith('_'));
        final data = jsonEncode(frame);
        if (to is String) {
          _tell(room.guests[to], data);
        } else {
          for (final entry in room.guests.entries) {
            if (entry.key != except) _tell(entry.value, data);
          }
        }
    }
  }

  void _hostGone(_Room room, WebSocket socket) {
    // A reconnecting host replaced this socket already; nothing to do.
    if (room.host != socket) return;
    room.host = null;
    room.hostLost(socket);
  }

  // ---------------------------------------------------------------- helpers

  static bool _isUpgrade(HttpRequest request) =>
      request.headers.value(HttpHeaders.connectionHeader)?.toLowerCase().contains(
            'upgrade',
          ) ==
          true &&
      request.headers.value(HttpHeaders.upgradeHeader)?.toLowerCase() ==
          'websocket';

  static Map<String, dynamic>? _parse(String raw) {
    try {
      final frame = jsonDecode(raw);
      return frame is Map<String, dynamic> ? frame : null;
    } on FormatException {
      return null;
    }
  }

  static bool _isAppFrame(Map<String, dynamic> frame) {
    final type = frame['t'];
    return type is String && !type.startsWith('_');
  }

  static void _tell(WebSocket? socket, Object? frame) {
    if (socket == null || socket.readyState != WebSocket.open) return;
    try {
      socket.add(frame is String ? frame : jsonEncode(frame));
    } catch (_) {
      // Closed between the check and the write.
    }
  }

  static void _reject(WebSocket socket, String code) {
    _tell(socket, {'t': 'error', 'message': code});
    socket.close();
  }
}

class _Room {
  _Room(this.name, this.relay);

  final String name;
  final JamRelay relay;
  WebSocket? host;
  final guests = <String, WebSocket>{};
  final hello = <String, String>{};
  int counter = 0;
  int maxGuests = 16;
  bool closed = false;
  Timer? graceTimer;

  /// The host disappeared without ending the room.
  void hostLost(WebSocket? socket) {
    if (closed) return;
    if (guests.isEmpty) {
      end();
      return;
    }
    graceTimer?.cancel();
    graceTimer = Timer(relay.grace, () => end(withReason: 'no-host'));
  }

  /// Closes everyone and forgets the room. [withReason] is sent to the guests
  /// first when the relay, not the host, is the one ending it.
  void end({String? withReason}) {
    if (closed) return;
    closed = true;
    graceTimer?.cancel();
    final sockets = [if (host != null) host!, ...guests.values];
    host = null;
    guests.clear();
    hello.clear();
    relay._rooms.remove(name);
    for (final socket in sockets) {
      if (withReason != null) JamRelay._tell(socket, {'t': 'error', 'message': withReason});
      socket.close();
    }
  }
}
