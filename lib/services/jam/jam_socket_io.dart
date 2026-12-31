import 'dart:async';
import 'dart:io';

import 'jam_socket_exception.dart';

Future<JamSocket> connectJamSocket(String url) async {
  WebSocket socket;
  try {
    socket = await WebSocket.connect(url);
  } on SocketException catch (e) {
    throw JamSocketException(
      'Could not reach the host (${e.osError?.message ?? e.message})',
    );
  } on WebSocketException catch (e) {
    throw JamSocketException(e.message);
  }
  return _IoJamSocket(socket);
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
