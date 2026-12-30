import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/ssh_config.dart';
import '../services/sftp_service.dart';
import '../services/ytdl_service.dart';
import '../services/yt_music_service.dart';

enum DownloadStage { idle, downloading, uploading }

class DownloadProvider extends ChangeNotifier {
  final YtdlService _ytdl = YtdlService();
  final YtMusicService _music = YtMusicService();
  final SftpService _sftp = SftpService();

  static const List<String> qualities = ['128K', '192K', '256K', '320K'];
  static const int _maxLogLines = 200;

  SshConfig _sshConfig = SshConfig.defaults;
  String _audioQuality = '192K';
  YtdlNaming _naming = YtdlNaming.songTitle;
  bool _embedCover = true;
  bool _musicTags = true;
  YtdlToolPaths? _tools;

  DownloadStage _stage = DownloadStage.idle;
  double? _progress;
  String _status = '';
  String? _error;
  final List<String> _log = [];
  Process? _process;
  bool _cancelled = false;

  DownloadProvider() {
    _load();
  }

  SshConfig get sshConfig => _sshConfig;
  String get audioQuality => _audioQuality;
  YtdlNaming get naming => _naming;
  bool get embedCover => _embedCover;
  bool get musicTags => _musicTags;
  YtdlToolPaths? get tools => _tools;
  DownloadStage get stage => _stage;
  double? get progress => _progress;
  String get status => _status;
  String? get error => _error;
  List<String> get log => List.unmodifiable(_log);
  bool get isBusy => _stage != DownloadStage.idle;

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final json = prefs.getString('ssh_config');
    if (json != null) {
      try {
        _sshConfig = SshConfig.fromJson(jsonDecode(json));
      } catch (_) {}
    }
    _audioQuality = prefs.getString('ytdl_audio_quality') ?? '192K';
    if (!qualities.contains(_audioQuality)) _audioQuality = '192K';
    _naming = YtdlNaming.values.firstWhere(
      (n) => n.name == prefs.getString('ytdl_naming'),
      orElse: () => YtdlNaming.songTitle,
    );
    _embedCover = prefs.getBool('ytdl_cover') ?? true;
    _musicTags = prefs.getBool('ytdl_music_tags') ?? true;
    _tools = YtdlService.locate();
    notifyListeners();
  }

  Future<void> saveSshConfig(SshConfig config) async {
    _sshConfig = config;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('ssh_config', jsonEncode(config.toJson()));
  }

  Future<void> setAudioQuality(String quality) async {
    _audioQuality = quality;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('ytdl_audio_quality', quality);
  }

  Future<void> setNaming(YtdlNaming naming) async {
    _naming = naming;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('ytdl_naming', naming.name);
  }

  Future<void> setEmbedCover(bool value) async {
    _embedCover = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('ytdl_cover', value);
  }

  Future<void> setMusicTags(bool value) async {
    _musicTags = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('ytdl_music_tags', value);
  }

  void clearError() {
    _error = null;
    notifyListeners();
  }

  Future<String?> _downloadCover(String? url, String dir) async {
    final coverUrl = url;
    if (coverUrl == null) return null;
    final bytes = await _music.fetchCover(coverUrl);
    if (bytes == null) {
      _appendLog('YouTube Music: album cover could not be downloaded');
      return null;
    }
    final file = File('$dir${Platform.pathSeparator}album_cover.jpg');
    await file.writeAsBytes(bytes, flush: true);
    _appendLog('Album cover: ${(bytes.length / 1024).round()} KB');
    return file.path;
  }

  Future<YtMusicLookup?> _lookupMusic(String url, YtdlToolPaths tools) async {
    final videoId = YtMusicService.videoIdFromUrl(url);
    if (videoId == null) return null;
    _status = 'Looking up YouTube Music...';
    notifyListeners();
    try {
      return await _music.lookup(videoId, tools, onLog: _appendLog);
    } catch (e) {
      _appendLog('YouTube Music lookup skipped: $e');
      return null;
    }
  }

  Future<List<String>> start(String url) async {
    if (isBusy) return const [];
    final tools = _tools;
    if (tools == null) {
      _error = 'yt-dlp was not found next to the app executable.';
      notifyListeners();
      return const [];
    }

    _cancelled = false;
    _error = null;
    _log.clear();
    _progress = null;
    _stage = DownloadStage.downloading;
    _status = 'Starting yt-dlp...';
    notifyListeners();

    try {
      final dir = await _downloadsDir();
      _appendLog('Output: $dir');
      final music = _musicTags ? await _lookupMusic(url, tools) : null;
      if (_cancelled) {
        _status = 'Cancelled';
        return const [];
      }
      final coverPath = _embedCover
          ? await _downloadCover(music?.song?.coverUrl, dir)
          : null;
      if (_cancelled) {
        _status = 'Cancelled';
        return const [];
      }
      _status = 'Starting yt-dlp...';
      notifyListeners();
      final files = await _ytdl.download(
        url: url,
        outputDir: dir,
        audioQuality: _audioQuality,
        naming: _naming,
        tools: tools,
        title: music?.title,
        artist: music?.song?.artists.join(', '),
        album: music?.song?.album,
        embedCover: _embedCover && coverPath == null,
        isCancelled: () => _cancelled,
        onProgress: (p) {
          if (p.fraction != null) _progress = p.fraction;
          _status = p.line;
          notifyListeners();
        },
        onLog: _appendLog,
        onStarted: (process) => _process = process,
      );
      _process = null;
      if (_cancelled) {
        _status = 'Cancelled';
        return const [];
      }
      if (coverPath != null) {
        for (final file in files) {
          _status = 'Embedding album cover...';
          notifyListeners();
          try {
            await _ytdl.embedCover(file, coverPath, tools);
          } catch (e) {
            _appendLog('$e');
          }
        }
        File(coverPath).deleteSync();
      }

      _stage = DownloadStage.uploading;
      _progress = null;
      _status = 'Connecting to ${_sshConfig.host}...';
      notifyListeners();

      final uploaded = <String>[];
      for (final file in files) {
        final name = file.uri.pathSegments.last;
        _status = 'Uploading $name...';
        notifyListeners();
        final result = await _sftp.upload(
          config: _sshConfig,
          file: file,
          onProgress: (sent, total) {
            final percent = total == 0 ? 0.0 : sent / total;
            _progress = percent;
            _status = 'Uploading $name ${(percent * 100).toStringAsFixed(0)}%';
            notifyListeners();
          },
        );
        uploaded.add(result.remotePath);
        _appendLog('Uploaded to ${result.remotePath}');
        if (result.newHostKey != null) {
          await saveSshConfig(
            _sshConfig.copyWith(knownHostKey: result.newHostKey),
          );
        }
      }

      _status = 'Done: ${uploaded.length} file(s) uploaded';
      _progress = null;
      return uploaded;
    } on YtdlException catch (e) {
      if (_cancelled) {
        _status = 'Cancelled';
      } else {
        _error = e.message;
        _status = 'Download failed';
      }
      return const [];
    } on SftpException catch (e) {
      _error = e.message;
      _status = 'Upload failed';
      return const [];
    } catch (e) {
      _error = e.toString();
      _status = 'Failed';
      return const [];
    } finally {
      _process = null;
      _stage = DownloadStage.idle;
      notifyListeners();
    }
  }

  void cancel() {
    if (_stage != DownloadStage.downloading) return;
    _cancelled = true;
    _process?.kill();
    notifyListeners();
  }

  Future<String> _downloadsDir() async {
    final base = await getApplicationSupportDirectory();
    return '${base.path}${Platform.pathSeparator}descargas';
  }

  void _appendLog(String line) {
    _log.add(line);
    if (_log.length > _maxLogLines) {
      _log.removeRange(0, _log.length - _maxLogLines);
    }
    notifyListeners();
  }
}
