import 'dart:async';

import 'jam_protocol.dart';
import 'jam_socket.dart';

enum JamClientStatus { connecting, connected, reconnecting, ended, rejected }

class JamClient {
  JamClient({
    required this.link,
    required this.name,
    required this.serverHash,
    String? clientId,
    Future<JamSocket> Function(String url)? connectSocket,
  }) : clientId =
            clientId ?? DateTime.now().microsecondsSinceEpoch.toRadixString(36),
       _connectSocket = connectSocket ?? connectJamSocket;

  final JamLink link;
  final String name;
  final String serverHash;
  final String clientId;
  final Future<JamSocket> Function(String url) _connectSocket;

  static const int maxReconnects = 20;

  final _messages = StreamController<JamMessage>.broadcast();
  final _status = StreamController<JamClientStatus>.broadcast();
  JamSocket? _socket;
  Timer? _pingTimer;
  Timer? _retryTimer;
  int _reconnects = 0;
  bool _closedByUser = false;
  int _bestRtt = 1 << 30;

  int clockOffsetMs = 0;
  int roundTripMs = 0;
  int pongs = 0;
  String? lastError;
  JamMember? me;

  Stream<JamMessage> get messages => _messages.stream;
  Stream<JamClientStatus> get status => _status.stream;
  bool get isConnected => _socket != null;

  int hostNowMs() => DateTime.now().millisecondsSinceEpoch + clockOffsetMs;

  Future<void> connect() async {
    _closedByUser = false;
    _status.add(
      _reconnects == 0
          ? JamClientStatus.connecting
          : JamClientStatus.reconnecting,
    );
    try {
      final socket = await _connectSocket(
        link.wsUrl,
      ).timeout(const Duration(seconds: 10));
      _socket = socket;
      socket.textMessages.listen(
        (raw) => _handle(JamMessage.parse(raw)),
        onDone: _disconnected,
        onError: (_) => _disconnected(),
        cancelOnError: true,
      );
      socket.add(
        JamMessage(JamMessage.hello, {
          'name': name,
          'server': serverHash,
          'cid': clientId,
        }).encode(),
      );
      _pingTimer?.cancel();
      _pingTimer = Timer.periodic(const Duration(seconds: 2), (_) => _ping());
      _ping();
    } catch (e) {
      lastError = jamDescribe(e);
      if (e is JamSocketException && e.fatal) {
        _closedByUser = true;
        _status.add(JamClientStatus.rejected);
        return;
      }
      _disconnected();
    }
  }

  void send(JamMessage message) {
    final socket = _socket;
    if (socket == null) return;
    try {
      socket.add(message.encode());
    } catch (_) {}
  }

  Future<void> close() async {
    _closedByUser = true;
    _pingTimer?.cancel();
    _retryTimer?.cancel();
    send(const JamMessage(JamMessage.leave));
    await _socket?.close();
    _socket = null;
    await _messages.close();
    await _status.close();
  }

  void dispose() {
    _closedByUser = true;
    _pingTimer?.cancel();
    _retryTimer?.cancel();
    _socket?.close();
  }

  void _ping() {
    send(
      JamMessage(JamMessage.ping, {
        't0': DateTime.now().millisecondsSinceEpoch,
      }),
    );
  }

  void _handle(JamMessage message) {
    switch (message.type) {
      case JamMessage.pong:
        final now = DateTime.now().millisecondsSinceEpoch;
        final t0 = (message.payload['t0'] as num?)?.toInt() ?? now;
        final t1 = (message.payload['t1'] as num?)?.toInt() ?? now;
        final rtt = now - t0;
        pongs++;
        if (rtt >= 0 && rtt < _bestRtt) {
          _bestRtt = rtt;
          roundTripMs = rtt;
          clockOffsetMs = t1 - (t0 + now) ~/ 2;
        }
        return;
      case JamMessage.welcome:
        me = JamMember(
          id: (message.payload['you'] as String?) ?? '',
          name: name,
        );
        _reconnects = 0;
        lastError = null;
        _status.add(JamClientStatus.connected);
        break;
      case JamMessage.ended:
        _closedByUser = true;
        _pingTimer?.cancel();
        _status.add(JamClientStatus.ended);
        return;
      case JamMessage.kicked:
        _closedByUser = true;
        _status.add(JamClientStatus.rejected);
        return;
    }
    _messages.add(message);
  }

  void _disconnected() {
    final socket = _socket;
    _socket = null;
    socket?.close();
    _pingTimer?.cancel();
    if (_closedByUser) return;
    if (_reconnects >= maxReconnects) {
      _closedByUser = true;
      _status.add(JamClientStatus.rejected);
      return;
    }
    final delay = Duration(seconds: 1 << _reconnects.clamp(0, 4));
    _reconnects++;
    _retryTimer?.cancel();
    _retryTimer = Timer(delay, connect);
  }
}

String jamDescribe(Object error) {
  if (error is JamSocketException) return error.message;
  if (error is TimeoutException) return 'The host did not answer in time';
  if (error is FormatException) return error.message;
  return error.toString();
}
