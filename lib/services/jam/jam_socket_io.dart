import 'dart:async';
import 'dart:io';

import 'jam_socket_exception.dart';

Future<JamSocket> connectJamSocket(String url) async {
  WebSocket socket;
  try {
    socket = await _connect(url);
  } on SocketException catch (e) {
    throw JamSocketException(
      'Could not reach the host (${e.osError?.message ?? e.message})',
    );
  } on WebSocketException catch (e) {
    throw JamSocketException(e.message);
  } on IOException catch (e) {
    throw JamSocketException('Could not reach the host ($e)');
  }
  return _IoJamSocket(socket);
}

/// `wss://` is tried first. The relay is served by the same site as the web app,
/// which only has TLS while a certificate is installed, so a refused secure
/// connection falls back to `ws://` once. A TLS failure (bad certificate) is
/// still an error: only a missing listener is a reason to downgrade.
Future<WebSocket> _connect(String url) async {
  if (!url.startsWith('wss://')) return WebSocket.connect(url);
  try {
    return await WebSocket.connect(url);
  } on SocketException {
    return WebSocket.connect('ws://${url.substring('wss://'.length)}');
  }
}

class _IoJamSocket implements JamSocket {
  final WebSocket _socket;

  _IoJamSocket(this._socket);

  @override
  Stream<String> get textMessages =>
      _socket.where((event) => event is String).cast<String>();

  @override
  void add(String data) => _socket.add(data);

  @override
  Future<void> close() => _socket.close();
}

abstract class JamSocket {
  Stream<String> get textMessages;
  void add(String data);
  Future<void> close();
}
