import 'dart:convert';
import 'dart:typed_data';

import 'package:shared_preferences/shared_preferences.dart';

class PlaylistCoverStore {
  PlaylistCoverStore._();
  static final PlaylistCoverStore instance = PlaylistCoverStore._();

  static const _prefix = 'playlist_cover_';

  String _key(String id) =>
      _prefix + id.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');

  Future<String?> _stored(String playlistId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_key(playlistId));
    if (raw == null || raw.isEmpty) return null;
    return 'data:image/png;base64,${base64Encode([for (final b in raw) int.parse(b)])}';
  }

  Future<String> pathFor(String playlistId) async =>
      await _stored(playlistId) ?? '';

  Future<String> saveCover(String playlistId, Uint8List bytes) async {
    final prefs = await SharedPreferences.getInstance();
    final dataUri = 'data:image/png;base64,${base64Encode(bytes)}';
    await prefs.setStringList(_key(playlistId), [
      for (final b in bytes) b.toString(),
    ]);
    return dataUri;
  }

  Future<String?> coverPathFor(String playlistId) => _stored(playlistId);

  Future<void> removeCover(String playlistId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key(playlistId));
  }

  Future<Map<String, String>> loadAll() async {
    final prefs = await SharedPreferences.getInstance();
    final result = <String, String>{};
    for (final key in prefs.getKeys()) {
      if (!key.startsWith(_prefix)) continue;
      final raw = prefs.getStringList(key);
      if (raw == null || raw.isEmpty) continue;
      result[key.substring(_prefix.length)] =
          'data:image/png;base64,${base64Encode([for (final b in raw) int.parse(b)])}';
    }
    return result;
  }
}
