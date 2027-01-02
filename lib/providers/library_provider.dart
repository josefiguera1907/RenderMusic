import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../models/song.dart';
import '../models/album.dart';
import '../models/artist.dart';
import '../models/playlist.dart';
import '../services/subsonic_api.dart';
import '../services/playlist_cover_store.dart';

class LibraryProvider extends ChangeNotifier {
  SubsonicApi? _api;

  List<Album> _recentAlbums = [];
  List<Album> _newestAlbums = [];
  List<Album> _mostPlayedAlbums = [];
  List<Artist> _artists = [];
  List<Playlist> _playlists = [];
  List<Song> _randomSongs = [];
  List<Song> _starredSongs = [];
  List<Song> _allSongs = [];
  final Map<String, List<Song>> _albumSongsCache = {};
  final Map<String, List<Song>> _artistSongsCache = {};
  final Map<String, List<Song>> _playlistSongsCache = {};
  final Map<String, String> _playlistCovers = {};

  bool _isLoading = false;
  bool _allSongsLoading = false;
  bool _loadInProgress = false;
  bool _scanInProgress = false;
  String? _lastScanType;
  String? _error;

  List<Album> get recentAlbums => _recentAlbums;
  List<Album> get newestAlbums => _newestAlbums;
  List<Album> get mostPlayedAlbums => _mostPlayedAlbums;
  List<Artist> get artists => _artists;
  List<Playlist> get playlists => _playlists;
  List<Song> get randomSongs => _randomSongs;
  List<Song> get starredSongs => _starredSongs;
  List<Song> get allSongs => _allSongs;
  bool get isLoading => _isLoading;
  bool get allSongsLoading => _allSongsLoading;
  bool get isScanning => _scanInProgress;
  String? get lastScanType => _lastScanType;
  String? get error => _error;

  String? playlistCoverPath(String playlistId) => _playlistCovers[playlistId];

  String coverArtUrl(String? coverArtId, {int size = 300}) {
    if (_api == null || coverArtId == null) return '';
    return _api!.getCoverArtUrl(coverArtId, size: size);
  }

  void setApi(SubsonicApi? api) {
    _api = api;
    if (api != null) {
      loadAll();
    } else {
      _clearAll();
    }
  }

  void _clearAll() {
    _recentAlbums = [];
    _newestAlbums = [];
    _mostPlayedAlbums = [];
    _artists = [];
    _playlists = [];
    _randomSongs = [];
    _starredSongs = [];
    _allSongs = [];
    _allSongsLoading = false;
    _albumSongsCache.clear();
    _artistSongsCache.clear();
    _playlistSongsCache.clear();
    notifyListeners();
  }

  Future<void> loadAll() async {
    if (_api == null) return;
    if (_loadInProgress) return;
    _loadInProgress = true;
    _isLoading = true;
    _error = null;
    _clearCaches();
    notifyListeners();

    final errors = <String>[];

    try {
      try {
        _recentAlbums = await _api!.getAlbumList(type: 'recent', size: 20);
      } catch (e) {
        errors.add('recent albums: $e');
      }

      try {
        _newestAlbums = await _api!.getAlbumList(type: 'newest', size: 20);
      } catch (e) {
        errors.add('newest albums: $e');
      }

      try {
        _mostPlayedAlbums = await _api!.getAlbumList(
          type: 'frequent',
          size: 20,
        );
      } catch (e) {
        errors.add('most played: $e');
      }

      try {
        _artists = await _api!.getArtists();
      } catch (e) {
        errors.add('artists: $e');
      }

      try {
        _playlists = _visiblePlaylists(await _api!.getPlaylists());
      } catch (e) {
        errors.add('playlists: $e');
      }

      try {
        _randomSongs = await _api!.getRandomSongs(size: 30);
      } catch (e) {
        errors.add('random songs: $e');
      }

      try {
        _starredSongs = await _api!.getStarredSongs();
      } catch (e) {
        errors.add('starred: $e');
      }

      loadAllSongs();

      if (errors.isNotEmpty) {
        _error = errors.join('\n');
      }
    } finally {
      _isLoading = false;
      _loadInProgress = false;
      notifyListeners();
    }
  }

  Future<void> loadAllSongs() async {
    if (_api == null) return;
    if (_allSongsLoading) return;
    _allSongsLoading = true;
    notifyListeners();
    try {
      final albums = await _api!.getAllAlbums();
      final result = <Song>[];
      const chunkSize = 10;
      for (var i = 0; i < albums.length; i += chunkSize) {
        final end = i + chunkSize > albums.length
            ? albums.length
            : i + chunkSize;
        final chunk = albums.sublist(i, end);
        final songLists = await Future.wait(
          chunk.map((a) => getAlbumSongs(a.id)),
        );
        for (final songs in songLists) {
          result.addAll(songs);
        }
      }
      _allSongs = result;
    } catch (e) {
      _error = e.toString();
    }
    _allSongsLoading = false;
    notifyListeners();
  }

  Future<List<Song>> getAlbumSongs(String albumId) async {
    if (_albumSongsCache.containsKey(albumId)) {
      return _albumSongsCache[albumId]!;
    }
    if (_api == null) return [];
    try {
      final songs = await _api!.getAlbumSongs(albumId);
      _albumSongsCache[albumId] = songs;
      return songs;
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      return [];
    }
  }

  Future<List<Song>> getArtistSongs(String artistId) async {
    if (_artistSongsCache.containsKey(artistId)) {
      return _artistSongsCache[artistId]!;
    }
    if (_api == null) return [];
    try {
      final songs = await _api!.getArtistSongs(artistId);
      _artistSongsCache[artistId] = songs;
      return songs;
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      return [];
    }
  }

  Future<List<Album>> getArtistAlbums(String artistId) async {
    if (_api == null) return [];
    try {
      return await _api!.getArtistAlbums(artistId);
    } catch (e) {
      return [];
    }
  }

  Future<List<Song>> getPlaylistSongs(
    String playlistId, {
    bool forceReload = false,
  }) async {
    if (!forceReload && _playlistSongsCache.containsKey(playlistId)) {
      return _playlistSongsCache[playlistId]!;
    }
    if (_api == null) return [];
    try {
      final songs = await _api!.getPlaylistSongs(playlistId);
      _playlistSongsCache[playlistId] = songs;
      return songs;
    } catch (e) {
      return [];
    }
  }

  List<Song>? getCachedPlaylistSongs(String playlistId) {
    return _playlistSongsCache[playlistId];
  }

  Future<bool> removeFromPlaylist(String playlistId, String songId) async {
    if (_api == null) return false;
    try {
      final songs = await getPlaylistSongs(playlistId);
      if (songs.isEmpty) return false;
      final indexes = <int>[
        for (var i = songs.length - 1; i >= 0; i--)
          if (songs[i].id == songId) i,
      ];
      if (indexes.isEmpty) return false;
      for (final index in indexes) {
        await _api!.removeFromPlaylist(playlistId, index);
      }
      final updated = List<Song>.from(songs)
        ..removeWhere((s) => s.id == songId);
      _playlistSongsCache[playlistId] = updated;
      await loadPlaylists();
      return true;
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      return false;
    }
  }

  Future<List<Song>> search(String query) async {
    if (_api == null) return [];
    try {
      return await _api!.search(query);
    } catch (e) {
      return [];
    }
  }

  List<Playlist> _visiblePlaylists(List<Playlist> all) {
    final username = _api?.config.username;
    return all.where((p) => p.isVisibleTo(username)).toList();
  }

  Future<void> loadPlaylists() async {
    if (_api == null) return;
    try {
      _playlists = _visiblePlaylists(await _api!.getPlaylists());
    } catch (e) {
      _error = e.toString();
    }
    notifyListeners();
  }

  Future<void> loadPlaylistCovers() async {
    final covers = await PlaylistCoverStore.instance.loadAll();
    _playlistCovers
      ..clear()
      ..addAll(covers);
    notifyListeners();
  }

  Future<void> setPlaylistCover(String playlistId, Uint8List bytes) async {
    final path = await PlaylistCoverStore.instance.saveCover(playlistId, bytes);
    _playlistCovers[playlistId] = path;
    notifyListeners();
  }

  Future<void> removePlaylistCover(String playlistId) async {
    await PlaylistCoverStore.instance.removeCover(playlistId);
    _playlistCovers.remove(playlistId);
    notifyListeners();
  }

  Future<bool> createPlaylist(
    String name, {
    List<String> songIds = const [],
    bool isPublic = true,
  }) async {
    if (_api == null) return false;
    try {
      await _api!.createPlaylist(name, songIds: songIds, isPublic: isPublic);
      await loadPlaylists();
      return true;
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      return false;
    }
  }

  Future<bool> createPlaylistWithCover(
    String name, {
    List<String> songIds = const [],
    Uint8List? coverBytes,
    bool isPublic = true,
  }) async {
    final ok = await createPlaylist(name, songIds: songIds, isPublic: isPublic);
    if (!ok) return false;
    Playlist? created;
    for (final p in _playlists) {
      if (p.name == name) {
        created = p;
        break;
      }
    }
    if (created == null) return true;
    if (isPublic && !created.isPublic) {
      await updatePlaylistPublic(created.id, true);
    }
    if (coverBytes != null) {
      await setPlaylistCover(created.id, coverBytes);
    }
    return true;
  }

  Future<bool> addToPlaylist(String playlistId, String songId) async {
    if (_api == null) return false;
    try {
      await _api!.addToPlaylist(playlistId, [songId]);
      await getPlaylistSongs(playlistId, forceReload: true);
      await loadPlaylists();
      return true;
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      return false;
    }
  }

  Future<bool> deletePlaylist(String playlistId) async {
    if (_api == null) return false;
    try {
      await _api!.deletePlaylist(playlistId);
      _playlists.removeWhere((p) => p.id == playlistId);
      await removePlaylistCover(playlistId);
      notifyListeners();
      return true;
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      return false;
    }
  }

  Future<bool> renamePlaylist(String playlistId, String name) async {
    if (_api == null) return false;
    try {
      await _api!.renamePlaylist(playlistId, name);
      await loadPlaylists();
      return true;
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      return false;
    }
  }

  Future<bool> updatePlaylistPublic(String playlistId, bool isPublic) async {
    if (_api == null) return false;
    try {
      await _api!.updatePlaylistPublic(playlistId, isPublic);
      await loadPlaylists();
      return true;
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      return false;
    }
  }

  Future<void> refresh() async => loadAll();

  Future<bool> scan({bool fullScan = true}) async {
    if (_api == null) return false;
    if (_scanInProgress) return false;
    _scanInProgress = true;
    _lastScanType = null;
    notifyListeners();
    try {
      // Navidrome only runs one scan at a time ("There can be only one").
      // If a scan (e.g. a quick scan from the host UI or the scheduler) is
      // already running, a new startScan is silently dropped. Wait for it first.
      if (!await _waitForCurrentScanToFinish()) {
        _error = 'A previous scan did not finish in time';
        notifyListeners();
        return false;
      }
      await _api!.startScan(fullScan: fullScan);
      final completed = await _waitForScanComplete();
      if (!completed) {
        _error = 'Library scan did not complete in time';
        notifyListeners();
        return false;
      }
      debugPrint(
        '[LibraryProvider] Scan finished. fullScan=$fullScan type=${_lastScanType ?? 'unknown'}',
      );
      if (fullScan && _lastScanType != null && _lastScanType != 'full') {
        debugPrint(
          '[LibraryProvider] WARN: requested full scan but server reported type=$_lastScanType',
        );
      }
      _clearCaches();
      await loadAll();
      return true;
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      return false;
    } finally {
      _scanInProgress = false;
      notifyListeners();
    }
  }

  Future<(bool?, String?)> _readScanStatus() async {
    try {
      final status = await _api!.getScanStatus();
      final v = status['scanning'];
      bool? scanning;
      if (v is bool) {
        scanning = v;
      } else if (v is String) {
        scanning = v.toLowerCase() == 'true';
      } else {
        scanning = false;
      }
      final scanType = status['scanType']?.toString();
      return (
        scanning,
        (scanType == null || scanType.isEmpty) ? null : scanType,
      );
    } catch (_) {
      return (null, null);
    }
  }

  Future<bool> _waitForCurrentScanToFinish() async {
    final stopwatch = Stopwatch()..start();
    while (stopwatch.elapsed < const Duration(minutes: 15)) {
      final (scanning, _) = await _readScanStatus();
      if (scanning == false || scanning == null) return true;
      await Future<void>.delayed(const Duration(seconds: 2));
    }
    return false;
  }

  Future<bool> _waitForScanComplete() async {
    final stopwatch = Stopwatch()..start();
    var sawScanning = false;
    var consecutiveErrors = 0;
    String? lastScanType;
    while (stopwatch.elapsed < const Duration(minutes: 30)) {
      await Future<void>.delayed(const Duration(seconds: 2));
      final (scanning, scanType) = await _readScanStatus();
      if (scanning == null) {
        consecutiveErrors++;
        if (consecutiveErrors >= 5) return false;
        continue;
      }
      consecutiveErrors = 0;
      if (scanType != null) lastScanType = scanType;
      if (scanning == true) {
        sawScanning = true;
      } else if (sawScanning ||
          stopwatch.elapsed > const Duration(seconds: 5)) {
        _lastScanType = lastScanType;
        return true;
      }
    }
    return false;
  }

  void _clearCaches() {
    _albumSongsCache.clear();
    _artistSongsCache.clear();
    _playlistSongsCache.clear();
  }
}
