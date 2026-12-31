import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/song.dart';
import '../models/ssh_config.dart';
import '../services/sftp_service.dart';
import '../services/subsonic_api.dart';
import '../services/ytdl_runner.dart';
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
  bool _skipDuplicates = true;
  YtdlToolPaths? _tools;
  String? _blocked;
  String? _blockedUrl;

  DownloadStage _stage = DownloadStage.idle;
  double? _progress;
  String _status = '';
  String? _error;
  final List<String> _log = [];
  YtdlRunHandle? _runHandle;
  bool _cancelled = false;

  DownloadProvider() {
    _load();
  }

  SshConfig get sshConfig => _sshConfig;
  String get audioQuality => _audioQuality;
  YtdlNaming get naming => _naming;
  bool get embedCover => _embedCover;
  bool get musicTags => _musicTags;
  bool get skipDuplicates => _skipDuplicates;
  String? get blocked => _blocked;
  String? get blockedUrl => _blockedUrl;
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
    _skipDuplicates = prefs.getBool('ytdl_skip_duplicates') ?? true;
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

  Future<void> setSkipDuplicates(bool value) async {
    _skipDuplicates = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('ytdl_skip_duplicates', value);
  }

  static List<String> titleCandidates(String cleanTitle) {
    final title = cleanTitle.trim();
    final candidates = <String>[title];
    final split = RegExp(r'^(.+?)\s+[-–—]\s+(.+)$').firstMatch(title);
    if (split != null) {
      final song = split.group(2)!.trim();
      if (song.isNotEmpty && !candidates.contains(song)) candidates.add(song);
    }
    return candidates;
  }

  static Song? findDuplicate(List<Song> songs, List<String> candidates) {
    final wanted = candidates
        .map(YtMusicService.normalize)
        .where((c) => c.isNotEmpty)
        .toSet();
    for (final song in songs) {
      if (wanted.contains(YtMusicService.normalize(song.title))) return song;
    }
    return null;
  }

  Future<Song?> _findInLibrary(
    SubsonicApi library,
    List<String> candidates,
  ) async {
    for (final candidate in candidates) {
      if (candidate.trim().length < 2) continue;
      try {
        _status = 'Checking your library...';
        notifyListeners();
        final songs = await library.search(
          candidate,
          artistCount: 0,
          albumCount: 0,
          songCount: 30,
        );
        final hit = findDuplicate(songs, candidates);
        if (hit != null) return hit;
      } catch (e) {
        _appendLog('Library check skipped: $e');
        return null;
      }
    }
    return null;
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

  Future<List<String>> start(
    String url, {
    SubsonicApi? library,
    bool force = false,
  }) async {
    if (isBusy) return const [];
    final tools = _tools;
    if (tools == null) {
      _error = 'yt-dlp was not found next to the app executable.';
      notifyListeners();
      return const [];
    }

    _cancelled = false;
    _error = null;
    _blocked = null;
    _blockedUrl = null;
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
      if (_skipDuplicates && !force && library != null) {
        final existing = await _checkLibrary(library, url, tools, music?.title);
        if (_cancelled) {
          _status = 'Cancelled';
          return const [];
        }
        if (existing != null) {
          _blocked =
              'Already in your library: "${existing.title}" '
              'by ${existing.artist}';
          _blockedUrl = url;
          _status = 'Skipped: already in your library';
          _appendLog(_blocked!);
          return const [];
        }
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
        onStarted: (handle) => _runHandle = handle,
      );
      _runHandle = null;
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
      final skipped = <String>[];
      for (final file in files) {
        final name = file.uri.pathSegments.last;
        _status = 'Uploading $name...';
        notifyListeners();
        final result = await _sftp.upload(
          config: _sshConfig,
          file: file,
          overwrite: force,
          onProgress: (sent, total) {
            final percent = total == 0 ? 0.0 : sent / total;
            _progress = percent;
            _status = 'Uploading $name ${(percent * 100).toStringAsFixed(0)}%';
            notifyListeners();
          },
        );
        if (result.newHostKey != null) {
          await saveSshConfig(
            _sshConfig.copyWith(knownHostKey: result.newHostKey),
          );
        }
        if (result.skipped) {
          skipped.add(result.remotePath);
          _appendLog('Already on the server: ${result.remotePath}');
          continue;
        }
        uploaded.add(result.remotePath);
        _appendLog('Uploaded to ${result.remotePath}');
      }

      _progress = null;
      if (uploaded.isEmpty && skipped.isNotEmpty) {
        _blocked = 'Already on the server: ${skipped.first}';
        _blockedUrl = url;
        _status = 'Skipped: already on the server';
      } else {
        _status =
            'Done: ${uploaded.length} file(s) uploaded'
            '${skipped.isEmpty ? '' : ', ${skipped.length} skipped (already on the server)'}';
      }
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
      _runHandle = null;
      _stage = DownloadStage.idle;
      notifyListeners();
    }
  }

  void cancel() {
    if (_stage != DownloadStage.downloading) return;
    _cancelled = true;
    _runHandle?.cancel();
    _runHandle = null;
    notifyListeners();
  }

  Future<Song?> _checkLibrary(
    SubsonicApi library,
    String url,
    YtdlToolPaths tools,
    String? title,
  ) async {
    var knownTitle = title;
    if (knownTitle == null || knownTitle.isEmpty) {
      try {
        final info = await _ytdl.fetchInfo(url, tools);
        knownTitle = info['title'] as String?;
      } catch (e) {
        _appendLog('Library check skipped: $e');
        return null;
      }
    }
    if (knownTitle == null || knownTitle.isEmpty) return null;
    final clean = YtdlService.previewTitle(title: knownTitle).title;
    final candidates = titleCandidates(clean);
    _appendLog('Checking library for "$clean"');
    return _findInLibrary(library, candidates);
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
