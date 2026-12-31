class YtdlToolPaths {
  final String ytdlp;
  final String? ffmpegDir;
  final bool embedded;

  const YtdlToolPaths({
    required this.ytdlp,
    this.ffmpegDir,
    this.embedded = false,
  });

  static const YtdlToolPaths android = YtdlToolPaths(
    ytdlp: 'library',
    embedded: true,
  );

  bool get hasFfmpeg => ffmpegDir != null || embedded;
}

class YtdlException implements Exception {
  final String message;

  const YtdlException(this.message);

  @override
  String toString() => message;
}
