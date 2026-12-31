import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'ytdl_runner.dart';
import 'ytdl_tools.dart';

export 'ytdl_tools.dart';

class YtdlProgress {
  final double? fraction;
  final String line;

  const YtdlProgress({this.fraction, required this.line});
}

enum YtdlNaming { songTitle, fullTitle }

class YtdlNamingOption {
  final YtdlNaming value;
  final String label;
  final String example;

  const YtdlNamingOption(this.value, this.label, this.example);
}

class YtdlService {
  static const String outputTemplate = '%(title)s.%(ext)s';

  static const List<YtdlNamingOption> namingOptions = [
    YtdlNamingOption(
      YtdlNaming.songTitle,
      'Song title',
      'High Forever (Marlon Hoffstadt Remix)',
    ),
    YtdlNamingOption(
      YtdlNaming.fullTitle,
      'Full video title',
      'High Forever (Marlon Hoffstadt Remix) ｜ Cyberpunk： Edgerunners 2 …',
    ),
  ];

  static const String _junkTerms =
      r'(?:official\s+)?(?:music\s+)?(?:lyric\s+)?(?:video|audio|visuali[sz]er|lyrics?)(?:\s+(?:official|oficial|hd|4k|hq|espa[ñn]ol))?'
      r'|m\s*/\s*v|mv|hd|4k|hq|(?:hd|4k)\s+remaster(?:ed)?'
      r'|v[íi]deo\s+oficial|audio\s+oficial|videoclip(?:\s+oficial)?|v[íi]deo\s*clipe(?:\s+oficial)?|oficial|official'
      r'|letra(?:\s*[/y\-]\s*lyrics?)?|con\s+letra|subtitulad[oa]|sub\s*espa[ñn]ol';

  static const String _separatorJunkTerms =
      r'official\s+(?:music\s+|lyric\s+)?(?:video|audio|visuali[sz]er|lyrics?)|music\s+video|lyric\s+(?:video|lyrics?)'
      r'|v[íi]deo\s+oficial|audio\s+oficial|videoclip(?:\s+oficial)?|v[íi]deo\s*clipe(?:\s+oficial)?|m\s*/\s*v'
      r'|lyrics?|letra(?:\s*[/y\-]\s*lyrics?)?|con\s+letra|subtitulad[oa]|sub\s*espa[ñn]ol';

  static const String _bareJunkTerms =
      r'lyrics?|letra|v[íi]deo\s+oficial|audio\s+oficial|videoclip(?:\s+oficial)?|v[íi]deo\s*clipe(?:\s+oficial)?|con\s+letra|subtitulad[oa]'
      r'|official\s+(?:music\s+|lyric\s+)?(?:video|audio|visuali[sz]er)|music\s+video|lyric\s+video';

  static const List<List<String>> titleCleaners = [
    [r'(?i)\s*[\(\[]\s*(?:' + _junkTerms + r')\s*[\)\]]', ''],
    [r'(?i)\s*[-–—~|／/\\｜]\s*(?:' + _separatorJunkTerms + r')\s*$', ''],
    [r'(?i)\s+(?:' + _bareJunkTerms + r')\s*$', ''],
  ];

  static const String _titleTrim = r'^\s+|\s+$|(\s*[-–—~|／/\\｜]\s*)+$';
  static const String _titleSpaces = r'\s{2,}';

  static const String trackToTitle = r'%(track|)s;%(title)s:^(?P<title>[^;]+);';
  static const String albumFromTitle = r'title:.*?[｜|]\s*(?P<ytdl_album>.+)$';
  static const String cutSuffix = r'\s*[｜|].*$';
  static const String adoptAlbum =
      r'%(album|)s;%(ytdl_album|)s:^;(?P<album>.+)$';

  static List<String> namingArgs(YtdlNaming naming) {
    const parse = '--parse-metadata';
    const replace = '--replace-in-metadata';
    if (naming == YtdlNaming.fullTitle) {
      return [parse, albumFromTitle, parse, adoptAlbum];
    }
    return [
      parse,
      trackToTitle,
      for (final cleaner in titleCleaners) ...[
        replace,
        'title',
        cleaner[0],
        cleaner[1],
      ],
      parse,
      albumFromTitle,
      replace,
      'title',
      cutSuffix,
      '',
      replace,
      'title',
      _titleTrim,
      '',
      replace,
      'title',
      _titleSpaces,
      ' ',
      parse,
      adoptAlbum,
    ];
  }

  static ({String title, String? album}) previewTitle({
    required String title,
    String? track,
    String? album,
    YtdlNaming naming = YtdlNaming.songTitle,
  }) {
    final songTitle = naming == YtdlNaming.songTitle;
    if (songTitle &&
        track != null &&
        track.isNotEmpty &&
        !track.contains(';')) {
      title = track;
    }
    if (songTitle) {
      for (final cleaner in titleCleaners) {
        title = _replace(title, cleaner[0], cleaner[1]);
      }
    }
    final suffix = RegExp(
      albumFromTitle.substring('title:'.length).replaceAll('(?P<', '(?<'),
    ).firstMatch(title)?.namedGroup('ytdl_album');
    if (songTitle) {
      title = _replace(title, cutSuffix, '');
      title = _replace(title, _titleTrim, '');
      title = _replace(title, _titleSpaces, ' ');
    }
    if ((album ?? '').isEmpty && suffix != null && suffix.isNotEmpty) {
      album = suffix;
    }
    return (title: title, album: album);
  }

  static String _replace(String input, String pattern, String replacement) {
    final ignoreCase = pattern.startsWith('(?i)');
    return input.replaceAll(
      RegExp(
        ignoreCase ? pattern.substring(4) : pattern,
        caseSensitive: !ignoreCase,
      ),
      replacement,
    );
  }

  static final RegExp _progressLine = RegExp(r'^\[download\]\s+([\d.]+)%');
  static const int _maxAttempts = 3;
  static final RegExp _transientError = RegExp(
    r'HTTP Error (403|408|429|5\d\d)|timed out|Connection (reset|refused|aborted)|Temporary failure|Network is unreachable|Unable to download',
    caseSensitive: false,
  );

  static YtdlToolPaths? locate() {
    if (kIsWeb) return null;
    if (Platform.isAndroid) return YtdlToolPaths.android;
    final exeDir = File(Platform.resolvedExecutable).parent.path;
    final sep = Platform.pathSeparator;
    final ext = Platform.isWindows ? '.exe' : '';
    for (final dir in [exeDir, '$exeDir${sep}bin']) {
      final ytdlp = File('$dir${sep}yt-dlp$ext');
      if (ytdlp.existsSync()) {
        return YtdlToolPaths(
          ytdlp: ytdlp.path,
          ffmpegDir: File('$dir${sep}ffmpeg$ext').existsSync() ? dir : null,
        );
      }
    }
    return null;
  }

  static YtdlRunner runnerFor(YtdlToolPaths tools) {
    if (tools.embedded) return AndroidYtdlRunner();
    return ProcessYtdlRunner(tools);
  }

  static String _templateLiteral(String value) {
    return value.replaceAll(RegExp(r'\s+'), ' ').trim().replaceAll(':', r'\:');
  }

  static List<String> titleArgs(String title) {
    return [
      '--parse-metadata',
      ' ${_templateLiteral(title)}:${r'\s*(?P<title>.+)\s*$'}',
    ];
  }

  static List<String> artistArgs(String artist) {
    return [
      '--parse-metadata',
      ' ${_templateLiteral(artist)}:${r'\s*(?P<artist>.+)\s*$'}',
    ];
  }

  static List<String> albumFallbackArgs(String album) {
    return [
      '--parse-metadata',
      '%(album|)s;${_templateLiteral(album)}'
          r':^;(?P<album>.+)$',
    ];
  }

  Future<void> embedCover(
    File audio,
    String coverPath,
    YtdlToolPaths tools,
  ) async {
    final temp = File('${audio.path}.temp.${audio.path.split('.').last}');
    final errors = <String>[];
    final exitCode = await runnerFor(tools).ffmpeg(
      [
        '-y',
        '-hide_banner',
        '-loglevel',
        'error',
        '-i',
        audio.path,
        '-i',
        coverPath,
        '-c',
        'copy',
        '-map',
        '0:0',
        '-map',
        '1:0',
        '-write_id3v1',
        '1',
        '-id3v2_version',
        '3',
        '-metadata:s:v',
        'title=Album cover',
        '-metadata:s:v',
        'comment=Cover (front)',
        temp.path,
      ],
      id: 'cover-${DateTime.now().microsecondsSinceEpoch}',
      onOutput: errors.add,
    );
    if (exitCode != 0 || !temp.existsSync()) {
      if (temp.existsSync()) temp.deleteSync();
      throw YtdlException(
        'ffmpeg could not embed the cover (${errors.join(' ').trim()})',
      );
    }
    temp.renameSync(audio.path);
  }

  Future<Map<String, dynamic>> fetchInfo(
    String url,
    YtdlToolPaths tools,
  ) async {
    final lines = <String>[];
    final errors = <String>[];
    final exitCode = await runnerFor(tools).run(
      ['-j', '--no-warnings', '--no-playlist', url],
      id: 'info-${DateTime.now().microsecondsSinceEpoch}',
      onOut: lines.add,
      onError: errors.add,
    );
    final jsonLine = lines.firstWhere(
      (l) => l.startsWith('{'),
      orElse: () => '',
    );
    if (exitCode != 0 || jsonLine.isEmpty) {
      final reason = errors.isEmpty ? '' : ': ${errors.last}';
      throw YtdlException('yt-dlp metadata failed (exit $exitCode)$reason');
    }
    return jsonDecode(jsonLine) as Map<String, dynamic>;
  }

  Future<List<File>> download({
    required String url,
    required String outputDir,
    required String audioQuality,
    required YtdlNaming naming,
    required YtdlToolPaths tools,
    String? title,
    String? artist,
    String? album,
    bool embedCover = true,
    bool playlist = false,
    bool Function()? isCancelled,
    void Function(YtdlProgress progress)? onProgress,
    void Function(String line)? onLog,
    void Function(YtdlRunHandle handle)? onStarted,
  }) async {
    await Directory(outputDir).create(recursive: true);

    final args = [
      '-f',
      'bestaudio/best',
      '-x',
      '--audio-format',
      'mp3',
      '--audio-quality',
      audioQuality,
      if (!playlist) '--no-playlist',
      '--retries',
      '5',
      '-N',
      '4',
      '--newline',
      '--progress',
      '--no-warnings',
      '--print',
      'after_move:filepath',
      '--embed-metadata',
      if (title != null && title.isNotEmpty) ...titleArgs(title),
      ...namingArgs(naming),
      if (artist != null && artist.isNotEmpty) ...artistArgs(artist),
      if (album != null && album.isNotEmpty) ...albumFallbackArgs(album),
      if (embedCover) ...['--convert-thumbnails', 'jpg', '--embed-thumbnail'],
      '-o',
      outputTemplate,
      '-P',
      outputDir,
      if (tools.ffmpegDir != null) ...['--ffmpeg-location', tools.ffmpegDir!],
      url,
    ];

    final runner = runnerFor(tools);
    try {
      await runner.ensureReady();
    } on YtdlException catch (e) {
      onLog?.call(e.message);
      rethrow;
    }

    final since = DateTime.now();
    for (var attempt = 1; ; attempt++) {
      try {
        return await _runOnce(
          runner,
          args,
          outputDir,
          since,
          onProgress,
          onLog,
          onStarted,
        );
      } on YtdlException catch (e) {
        final cancelled = isCancelled?.call() ?? false;
        if (attempt > _maxAttempts ||
            cancelled ||
            !_transientError.hasMatch(e.message)) {
          rethrow;
        }
        onLog?.call('Transient error, retrying ($attempt/$_maxAttempts)...');
        await Future<void>.delayed(const Duration(seconds: 2));
      }
    }
  }

  static Future<List<File>> _runOnce(
    YtdlRunner runner,
    List<String> args,
    String outputDir,
    DateTime since,
    void Function(YtdlProgress progress)? onProgress,
    void Function(String line)? onLog,
    void Function(YtdlRunHandle handle)? onStarted,
  ) async {
    final id = 'run-${DateTime.now().microsecondsSinceEpoch}';
    final printedPaths = <String>[];
    final errorLines = <String>[];

    onStarted?.call(YtdlRunHandle(() => runner.cancel(id)));

    final exitCode = await runner.run(
      args,
      id: id,
      onOut: (line) {
        final trimmed = line.trim();
        if (trimmed.isEmpty) return;
        final match = _progressLine.firstMatch(trimmed);
        if (match != null) {
          onProgress?.call(
            YtdlProgress(
              fraction: (double.tryParse(match.group(1)!) ?? 0) / 100,
              line: trimmed.replaceFirst('[download]', '').trim(),
            ),
          );
        } else if (trimmed.startsWith('[')) {
          onLog?.call(trimmed);
          onProgress?.call(YtdlProgress(line: trimmed));
        } else {
          printedPaths.add(trimmed);
        }
      },
      onError: (line) {
        final trimmed = line.trim();
        if (trimmed.isEmpty) return;
        errorLines.add(trimmed);
        onLog?.call(trimmed);
      },
    );

    if (exitCode != 0) {
      final reason = errorLines.lastWhere(
        (l) => l.startsWith('ERROR'),
        orElse: () => errorLines.isEmpty ? '' : errorLines.last,
      );
      throw YtdlException(
        'yt-dlp exited with code $exitCode${reason.isEmpty ? '' : ': $reason'}',
      );
    }

    final files = printedPaths
        .map((p) => File(p))
        .where((f) => f.existsSync())
        .toList();
    if (files.isEmpty) {
      files.addAll(
        Directory(outputDir).listSync().whereType<File>().where(
          (f) =>
              f.path.toLowerCase().endsWith('.mp3') &&
              f.lastModifiedSync().isAfter(since),
        ),
      );
      files.sort((a, b) => a.path.compareTo(b.path));
    }
    if (files.isEmpty) {
      throw const YtdlException('yt-dlp finished but no MP3 was produced');
    }
    return files;
  }
}
