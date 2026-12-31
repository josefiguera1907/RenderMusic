import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import 'ytdl_tools.dart';

typedef LineSink = void Function(String line);

class YtdlRunHandle {
  final void Function() _cancel;

  YtdlRunHandle(this._cancel);

  void cancel() => _cancel();
}

abstract class YtdlRunner {
  Future<void> ensureReady();

  Future<int> run(
    List<String> args, {
    required String id,
    required LineSink onOut,
    required LineSink onError,
  });

  Future<void> cancel(String id);

  Future<int> ffmpeg(
    List<String> args, {
    required String id,
    required LineSink onOutput,
  });
}

class ProcessYtdlRunner implements YtdlRunner {
  final YtdlToolPaths tools;
  final Map<String, Process> _processes = {};

  ProcessYtdlRunner(this.tools);

  @override
  Future<void> ensureReady() async {}

  @override
  Future<int> run(
    List<String> args, {
    required String id,
    required LineSink onOut,
    required LineSink onError,
  }) async {
    final process = await Process.start(
      tools.ytdlp,
      args,
      environment: processEnvironment(tools),
    );
    _processes[id] = process;
    try {
      await Future.wait([
        _pump(process.stdout, onOut),
        _pump(process.stderr, onError),
      ]);
      return await process.exitCode;
    } finally {
      _processes.remove(id);
    }
  }

  @override
  Future<void> cancel(String id) async {
    _processes[id]?.kill();
  }

  @override
  Future<int> ffmpeg(
    List<String> args, {
    required String id,
    required LineSink onOutput,
  }) async {
    final process = await Process.start(ffmpegExecutable(tools), args);
    _processes[id] = process;
    try {
      await Future.wait([
        _pump(process.stdout, onOutput),
        _pump(process.stderr, onOutput),
      ]);
      return await process.exitCode;
    } finally {
      _processes.remove(id);
    }
  }

  static Future<void> _pump(Stream<List<int>> stream, LineSink sink) async {
    await for (final line
        in stream
            .transform(const Utf8Decoder(allowMalformed: true))
            .transform(const LineSplitter())) {
      sink(line);
    }
  }
}

String ffmpegExecutable(YtdlToolPaths tools) {
  final dir = tools.ffmpegDir;
  if (dir == null) return 'ffmpeg';
  return '$dir${Platform.pathSeparator}ffmpeg${Platform.isWindows ? '.exe' : ''}';
}

Map<String, String> processEnvironment(YtdlToolPaths tools) {
  final env = Map<String, String>.from(Platform.environment);
  env['PYTHONUTF8'] = '1';
  env['PYTHONIOENCODING'] = 'utf-8';
  final dir = tools.ffmpegDir;
  if (dir != null) {
    final key = env.keys.firstWhere(
      (k) => k.toUpperCase() == 'PATH',
      orElse: () => 'PATH',
    );
    final current = env[key];
    env[key] = current == null || current.isEmpty
        ? dir
        : '$dir${Platform.pathSeparator}$current';
  }
  return env;
}

class AndroidYtdlRunner implements YtdlRunner {
  static const MethodChannel ytdlChannel = MethodChannel('rendermusic/ytdl');
  static const MethodChannel ffmpegChannel = MethodChannel(
    'rendermusic/ffmpeg',
  );

  final Map<String, ({LineSink out, LineSink err})> _sinks = {};
  Future<void>? _ready;

  AndroidYtdlRunner() {
    ytdlChannel.setMethodCallHandler(_handle);
    ffmpegChannel.setMethodCallHandler(_handle);
  }

  Future<Object?> _handle(MethodCall call) async {
    if (call.method != 'line') return null;
    final args = (call.arguments as Map).cast<String, Object?>();
    final sink = _sinks[args['id']];
    final line = args['line'] as String? ?? '';
    if (line.isEmpty) return null;
    if (sink == null) return null;
    (args['stream'] == 'err' ? sink.err : sink.out)(line);
    return null;
  }

  @override
  Future<void> ensureReady() {
    return _ready ??= () async {
      try {
        await ytdlChannel.invokeMethod<bool>('init');
      } on PlatformException catch (e) {
        _ready = null;
        throw YtdlException('yt-dlp could not start: ${e.message}');
      } on MissingPluginException {
        _ready = null;
        throw const YtdlException('yt-dlp is not available on this device');
      }
    }();
  }

  @override
  Future<int> run(
    List<String> args, {
    required String id,
    required LineSink onOut,
    required LineSink onError,
  }) async {
    await ensureReady();
    _sinks[id] = (out: onOut, err: onError);
    try {
      final result = await ytdlChannel.invokeMethod<Map>('run', {
        'id': id,
        'args': args,
      });
      final map = (result ?? const {}).cast<String, Object?>();
      final err = map['err'] as String? ?? '';
      if (err.isNotEmpty) onError(err);
      return (map['exit'] as num?)?.toInt() ?? 1;
    } on PlatformException catch (e) {
      onError(e.message ?? 'yt-dlp failed');
      return 1;
    } finally {
      _sinks.remove(id);
    }
  }

  @override
  Future<void> cancel(String id) async {
    await ytdlChannel.invokeMethod<bool>('cancel', {'id': id});
  }

  @override
  Future<int> ffmpeg(
    List<String> args, {
    required String id,
    required LineSink onOutput,
  }) async {
    await ensureReady();
    _sinks[id] = (out: onOutput, err: onOutput);
    try {
      final result = await ffmpegChannel.invokeMethod<Map>('run', {
        'id': id,
        'args': args,
      });
      final map = (result ?? const {}).cast<String, Object?>();
      final err = map['err'] as String? ?? '';
      if (err.isNotEmpty) onOutput(err);
      return (map['exit'] as num?)?.toInt() ?? 1;
    } on PlatformException catch (e) {
      onOutput(e.message ?? 'ffmpeg failed');
      return 1;
    } finally {
      _sinks.remove(id);
    }
  }
}
