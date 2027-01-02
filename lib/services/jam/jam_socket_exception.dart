class JamSocketException implements Exception {
  final String message;
  final bool fatal;

  const JamSocketException(this.message, {this.fatal = false});

  @override
  String toString() => message;
}
