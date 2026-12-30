import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/server_config.dart';
import '../models/song.dart';
import '../models/album.dart';
import '../models/artist.dart';
import '../models/playlist.dart';

class SubsonicApi {
  final ServerConfig config;
  String? _cachedAuthParams;

  SubsonicApi(this.config);

  String get _baseUrl => config.url.replaceAll(RegExp(r'/+$'), '');

  String _getAuthParams() {
    final cached = _cachedAuthParams;
    if (cached != null) return cached;
    final salt = _generateSalt();
    final token = md5.convert(utf8.encode(config.password + salt)).toString();
    return _cachedAuthParams =
        'u=${config.username}&t=$token&s=$salt&v=1.16.1&c=RenderMusic&f=json';
  }

  String _generateSalt() {
    final random = DateTime.now().millisecondsSinceEpoch;
    return random.toRadixString(16);
  }

  List<dynamic> _asList(dynamic value) {
    if (value == null) return [];
    if (value is List) return value;
    if (value is Map) return [value];
    return [];
  }

  Future<Map<String, dynamic>> _get(
    String endpoint, [
    Map<String, String>? extraParams,
  ]) async {
    return _getRaw(endpoint, extraParams?.entries.toList() ?? const []);
  }

  Future<Map<String, dynamic>> _getRaw(
    String endpoint,
    List<MapEntry<String, String>> extraParams,
  ) async {
    final auth = _getAuthParams();
    final buffer = StringBuffer('$_baseUrl/rest/$endpoint?$auth');
    for (final entry in extraParams) {
      buffer.write('&${entry.key}=${Uri.encodeComponent(entry.value)}');
    }
    debugPrint('[SubsonicAPI] GET $endpoint');
    final response = await http.get(Uri.parse(buffer.toString()));
    if (response.statusCode != 200) {
      debugPrint('[SubsonicAPI] ERROR $endpoint: HTTP ${response.statusCode}');
      throw Exception('Server error: ${response.statusCode}');
    }
    final data = json.decode(response.body);
    if (data['subsonic-response']?['status'] == 'failed') {
      final msg =
          data['subsonic-response']?['error']?['message'] ?? 'API Error';
      debugPrint('[SubsonicAPI] ERROR $endpoint: $msg');
      throw Exception(msg);
    }
    debugPrint('[SubsonicAPI] OK $endpoint');
    return data['subsonic-response'];
  }

  Future<bool> ping() async {
    try {
      final data = await _get('ping');
      return data['status'] == 'ok';
    } catch (e) {
      return false;
    }
  }

  Future<bool> getCurrentUserIsAdmin() async {
    try {
      final data = await _get('getUser', {'username': config.username});
      final user = data['user'];
      if (user is! Map) return false;
      final adminRole = user['adminRole'];
      if (adminRole is bool) return adminRole;
      if (adminRole is String) return adminRole.toLowerCase() == 'true';
      return false;
    } catch (e) {
      return false;
    }
  }

  Future<List<Song>> getAlbumSongs(String albumId) async {
    final data = await _get('getAlbum', {'id': albumId});
    final songList = _asList(data['album']?['song']);
    return songList.map((s) => Song.fromJson(s)).toList();
  }

  Future<List<Album>> getAlbumList({
    String type = 'recent',
    int size = 50,
    int offset = 0,
  }) async {
    final data = await _get('getAlbumList2', {
      'type': type,
      'size': size.toString(),
      'offset': offset.toString(),
    });
    final albumList = _asList(data['albumList2']?['album']);
    return albumList.map((a) => Album.fromJson(a)).toList();
  }

  Future<List<Album>> getAllAlbums({int pageSize = 500}) async {
    final List<Album> all = [];
    var offset = 0;
    while (true) {
      final page = await getAlbumList(
        type: 'alphabeticalByName',
        size: pageSize,
        offset: offset,
      );
      all.addAll(page);
      if (page.length < pageSize) break;
      offset += pageSize;
    }
    return all;
  }

  Future<List<Artist>> getArtists() async {
    final data = await _get('getArtists');
    final indexMap = _asList(data['artists']?['index']);
    final List<Artist> allArtists = [];
    for (final index in indexMap) {
      final artistList = _asList(index['artist']);
      allArtists.addAll(artistList.map((a) => Artist.fromJson(a)));
    }
    return allArtists;
  }

  Future<List<Song>> getArtistSongs(String artistId) async {
    final data = await _get('getArtist', {'id': artistId});
    final albumList = _asList(data['artist']?['album']);
    final List<Song> allSongs = [];
    for (final album in albumList) {
      final songs = await getAlbumSongs(album['id'].toString());
      allSongs.addAll(songs);
    }
    return allSongs;
  }

  Future<List<Album>> getArtistAlbums(String artistId) async {
    final data = await _get('getArtist', {'id': artistId});
    final albumList = _asList(data['artist']?['album']);
    return albumList.map((a) => Album.fromJson(a)).toList();
  }

  Future<List<Playlist>> getPlaylists() async {
    final data = await _get('getPlaylists');
    final playlistList = _asList(data['playlists']?['playlist']);
    return playlistList.map((p) => Playlist.fromJson(p)).toList();
  }

  Future<List<Song>> getPlaylistSongs(String playlistId) async {
    final data = await _get('getPlaylist', {'id': playlistId});
    final entryList = _asList(data['playlist']?['entry']);
    return entryList.map((s) => Song.fromJson(s)).toList();
  }

  Future<List<Song>> search(
    String query, {
    int artistCount = 10,
    int albumCount = 10,
    int songCount = 20,
  }) async {
    final data = await _get('search3', {
      'query': query,
      'artistCount': artistCount.toString(),
      'albumCount': albumCount.toString(),
      'songCount': songCount.toString(),
    });
    final songList = _asList(data['searchResult3']?['song']);
    return songList.map((s) => Song.fromJson(s)).toList();
  }

  String getStreamUrl(String songId) {
    return '$_baseUrl/rest/stream?id=$songId&${_getAuthParams()}';
  }

  String getCoverArtUrl(String? coverArtId, {int size = 300}) {
    if (coverArtId == null) return '';
    return '$_baseUrl/rest/getCoverArt?id=$coverArtId&${_getAuthParams()}&size=$size';
  }

  Future<List<Song>> getRandomSongs({int size = 50}) async {
    final data = await _get('getRandomSongs', {'size': size.toString()});
    final songList = _asList(data['randomSongs']?['song']);
    return songList.map((s) => Song.fromJson(s)).toList();
  }

  Future<List<Song>> getStarredSongs() async {
    final data = await _get('getStarred2');
    final songList = _asList(data['starred2']?['song']);
    return songList.map((s) => Song.fromJson(s)).toList();
  }

  Future<void> createPlaylist(
    String name, {
    List<String> songIds = const [],
    bool isPublic = true,
  }) async {
    await _getRaw('createPlaylist', [
      MapEntry('name', name),
      MapEntry('public', isPublic ? 'true' : 'false'),
      for (final id in songIds) MapEntry('songId', id),
    ]);
  }

  Future<void> addToPlaylist(String playlistId, List<String> songIds) async {
    await _getRaw('updatePlaylist', [
      MapEntry('playlistId', playlistId),
      for (final id in songIds) MapEntry('songIdToAdd', id),
    ]);
  }

  Future<void> removeFromPlaylist(String playlistId, int songIndex) async {
    await _getRaw('updatePlaylist', [
      MapEntry('playlistId', playlistId),
      MapEntry('songIndexToRemove', songIndex.toString()),
    ]);
  }

  Future<void> renamePlaylist(String playlistId, String name) async {
    await _getRaw('updatePlaylist', [
      MapEntry('playlistId', playlistId),
      MapEntry('name', name),
    ]);
  }

  Future<void> updatePlaylistPublic(String playlistId, bool isPublic) async {
    await _getRaw('updatePlaylist', [
      MapEntry('playlistId', playlistId),
      MapEntry('public', isPublic ? 'true' : 'false'),
    ]);
  }

  Future<void> deletePlaylist(String playlistId) async {
    await _get('deletePlaylist', {'id': playlistId});
  }

  Future<void> scrobble(String songId, {bool submission = true}) async {
    await _get('scrobble', {'id': songId, 'submission': submission.toString()});
  }

  Future<void> startScan({bool fullScan = false}) async {
    await _getRaw('startScan', [if (fullScan) MapEntry('fullScan', 'true')]);
  }

  Future<Map<String, dynamic>> getScanStatus() async {
    final data = await _get('getScanStatus');
    final raw = data['scanStatus'];
    if (raw is! Map) {
      throw Exception('Missing scanStatus in response');
    }
    return raw.map((k, v) => MapEntry(k.toString(), v));
  }
}
