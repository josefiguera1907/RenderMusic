import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

class PlaylistCoverStore {
  PlaylistCoverStore._();
  static final PlaylistCoverStore instance = PlaylistCoverStore._();

  Future<Directory> _dir() async {
    final base = await getApplicationSupportDirectory();
    final dir = Directory(
      '${base.path}${Platform.pathSeparator}playlist_covers',
    );
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  String _sanitize(String id) => id.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');

  Future<String> pathFor(String playlistId) async {
    final dir = await _dir();
    return '${dir.path}${Platform.pathSeparator}${_sanitize(playlistId)}.png';
  }

  Future<String> saveCover(String playlistId, Uint8List bytes) async {
    final path = await pathFor(playlistId);
    await File(path).writeAsBytes(bytes);
    return path;
  }

  Future<String?> coverPathFor(String playlistId) async {
    final path = await pathFor(playlistId);
    final file = File(path);
    return await file.exists() ? path : null;
  }

  Future<void> removeCover(String playlistId) async {
    final file = File(await pathFor(playlistId));
    if (await file.exists()) {
      await file.delete();
    }
  }

  Future<Map<String, String>> loadAll() async {
    final dir = await _dir();
    final result = <String, String>{};
    await for (final entity in dir.list()) {
      if (entity is File && entity.path.endsWith('.png')) {
        final name = entity.uri.pathSegments.last.replaceAll(
          RegExp(r'\.png$'),
          '',
        );
        result[name] = entity.path;
      }
    }
    return result;
  }
}
