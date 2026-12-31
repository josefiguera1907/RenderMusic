Future<JamSocket> connectJamSocket(String url) =>
    throw UnsupportedError('Jam sockets are not available on this platform');

abstract class JamSocket {
  Stream<String> get textMessages;
  void add(String data);
  Future<void> close();
}
