import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'jam_protocol.dart';

typedef JamRequestHandler = void Function(JamMember member, JamMessage message);

class JamServer {
  JamServer({required this.hostName, required this.serverHash});

  static const int maxMembers = 8;

  final String hostName;
  final String serverHash;
  final String token = _randomToken();
  final Map<String, WebSocket> _sockets = {};
  final Map<String, JamMember> _members = {};
  final Map<String, String> _clientIds = {};

  HttpServer? _http;
  JamState state = JamState.empty;
  JamRequestHandler? onRequest;
  VoidCallback? onMembersChanged;

  int get port => _http?.port ?? 0;
  bool get isRunning => _http != null;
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

  Future<void> start() async {
    if (_http != null) return;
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
    _http = await HttpServer.bind(InternetAddress.anyIPv4, 0);
    _http!.listen(_handleRequest);
  }

  Future<void> stop() async {
    broadcast(const JamMessage(JamMessage.ended));
    for (final socket in _sockets.values) {
      await socket.close();
    }
    _sockets.clear();
    _members.clear();
    await _http?.close(force: true);
    _http = null;
  }

  void broadcast(JamMessage message, {String? except}) {
    final data = message.encode();
    for (final entry in _sockets.entries) {
      if (entry.key == except) continue;
      try {
        entry.value.add(data);
      } catch (_) {}
    }
  }

  void kick(String memberId) {
    final socket = _sockets[memberId];
    socket?.add(const JamMessage(JamMessage.kicked).encode());
    socket?.close();
    _removeMember(memberId);
  }

  void _removeMember(String id) {
    _sockets.remove(id);
    if (_members.remove(id) != null) {
      _clientIds.removeWhere((_, value) => value == id);
      onMembersChanged?.call();
    }
  }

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
    _accept(socket);
  }

  Future<void> _accept(WebSocket socket) async {
    final hello = Completer<JamMessage?>();
    var registered = false;
    var id = '';
    socket.listen(
      (raw) {
        JamMessage message;
        try {
          message = JamMessage.parse(raw as String);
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
          socket.add(
            JamMessage(JamMessage.pong, {
              't0': message.payload['t0'],
              't1': DateTime.now().millisecondsSinceEpoch,
            }).encode(),
          );
          return;
        }
        if (message.type == JamMessage.leave) {
          socket.close();
          return;
        }
        onRequest?.call(_members[id] ?? JamMember(id: id, name: ''), message);
      },
      onDone: () {
        if (!hello.isCompleted) hello.complete(null);
        if (registered) _removeMember(id);
      },
      onError: (e) {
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
      await socket.close();
      return;
    }
    final name = ((greeting.payload['name'] as String?) ?? '').trim();
    final server = greeting.payload['server'] as String? ?? '';
    if (name.isEmpty) {
      await socket.close();
      return;
    }
    if (server != serverHash) {
      socket.add(
        JamMessage(JamMessage.error, {'message': 'different-server'}).encode(),
      );
      await socket.close();
      return;
    }
    final clientId = greeting.payload['cid'] as String? ?? '';
    final existing = clientId.isEmpty ? null : _clientIds[clientId];
    if (existing != null) {
      await _sockets[existing]?.close();
      _sockets.remove(existing);
    }
    id = existing ?? _newId();
    if (clientId.isNotEmpty) _clientIds[clientId] = id;
    final member = JamMember(id: id, name: name);
    _sockets[id] = socket;
    _members[id] = member;
    registered = true;
    onMembersChanged?.call();
    socket.add(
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
