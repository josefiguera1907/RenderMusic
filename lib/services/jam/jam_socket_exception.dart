class JamSocketException implements Exception {
  final String message;

  const JamSocketException(this.message);

  @override
  String toString() => message;
}
