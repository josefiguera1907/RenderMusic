import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart';

import 'jam_protocol.dart';
import 'jam_socket_exception.dart';

Future<JamSocket> connectJamSocket(String url) async {
  if (url.startsWith('ws://') && window.location.protocol == 'https:') {
    final host = Uri.parse(url).host;
    if (host != 'localhost' && host != '127.0.0.1' && host != '::1') {
      throw const JamSocketException(
        'This page is loaded over HTTPS, so the browser blocks insecure ws:// '
        'connections to the Jam. Open the web app over http:// or join from '
        'the desktop or Android app.',
        fatal: true,
      );
    }
  }
  final target = Uri.parse(url).host;
  final crossNetwork =
      JamLink.isLanHost(target) && !JamLink.isLanHost(window.location.hostname);
  final hint = crossNetwork
      ? ' Browsers block a page served from the internet from reaching '
            'devices on your local network. Open the web app from your local '
            'network (for example http://192.168.x.x) or join with the '
            'Android or desktop app.'
      : '';
  final socket = WebSocket(url);
  final completer = Completer<void>();
  socket.onopen = (Event _) {
    if (!completer.isCompleted) completer.complete();
  }.toJS;
  socket.onerror = (Event _) {
    if (!completer.isCompleted) {
      completer.completeError(
        JamSocketException('Could not reach the host.$hint'),
      );
    }
  }.toJS;
  socket.onclose = (Event _) {
    if (!completer.isCompleted) {
      completer.completeError(
        JamSocketException('The host refused the connection.$hint'),
      );
    }
  }.toJS;
  await completer.future;
  return _WebJamSocket(socket);
}

class _WebJamSocket implements JamSocket {
  final WebSocket _socket;
  final _messages = StreamController<String>();

  _WebJamSocket(this._socket) {
    _socket.onmessage = (MessageEvent event) {
      final data = event.data;
      if (data.isA<JSString>() && !_messages.isClosed) {
        _messages.add((data as JSString).toDart);
      }
    }.toJS;
    _socket.onclose = (Event _) {
      if (!_messages.isClosed) _messages.close();
    }.toJS;
    _socket.onerror = (Event _) {
      if (!_messages.isClosed) {
        _messages.addError(const JamSocketException('Connection error'));
        _messages.close();
      }
    }.toJS;
  }

  @override
  Stream<String> get textMessages => _messages.stream;

  @override
  void add(String data) {
    if (_socket.readyState == WebSocket.OPEN) _socket.send(data.toJS);
  }

  @override
  Future<void> close() async {
    if (_socket.readyState == WebSocket.OPEN ||
        _socket.readyState == WebSocket.CONNECTING) {
      _socket.close();
    }
    if (!_messages.isClosed) _messages.close();
  }
}

abstract class JamSocket {
  Stream<String> get textMessages;
  void add(String data);
  Future<void> close();
}
