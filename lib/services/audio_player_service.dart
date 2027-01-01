import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/song.dart';
import 'player_engine.dart';

export 'player_engine.dart' show EngineTrack;

enum PlayerRepeatMode { off, all, one }

class AudioPlayerService {
  final PlayerEngine _engine = createPlayerEngine();
  List<Song> _queue = [];
  int _currentIndex = -1;
  bool _isShuffled = false;
  PlayerRepeatMode _repeatMode = PlayerRepeatMode.off;
  String _baseUrl = '';
  String _authParams = '';

  PlayerEngine get engine => _engine;
  List<Song> get queue => _queue;
  int get currentIndex => _currentIndex;
  Song? get currentSong => _currentIndex >= 0 && _currentIndex < _queue.length
      ? _queue[_currentIndex]
      : null;
  bool get isShuffled => _isShuffled;
  PlayerRepeatMode get repeatMode => _repeatMode;

  Stream<Duration> get positionStream => _engine.positionStream;
  Stream<Duration?> get durationStream => _engine.durationStream;
  Stream<bool> get playingStream => _engine.playingStream;
  Stream<bool> get completedStream => _engine.completedStream;

  Duration get position => _engine.position;
  Duration? get duration => _engine.duration;
  bool get playing => _engine.playing;

  void configure({required String baseUrl, required String authParams}) {
    _baseUrl = baseUrl.replaceAll(RegExp(r'/+$'), '');
    _authParams = authParams;
  }

  String _streamUrl(String songId) {
    return '$_baseUrl/rest/stream?id=$songId&$_authParams';
  }

  EngineTrack _track(Song song) {
    final cover = song.coverArtId;
    return EngineTrack(
      url: _streamUrl(song.id),
      id: song.id,
      title: song.title,
      artist: song.artist,
      album: song.album,
      artUrl: cover == null
          ? null
          : '$_baseUrl/rest/getCoverArt?id=$cover&$_authParams&size=300',
      duration: song.duration == null
          ? null
          : Duration(seconds: song.duration!),
    );
  }

  Future<void> playSong(Song song, {List<Song>? queue, int? index}) async {
    if (queue != null) {
      _queue = List.from(queue);
      _currentIndex = index ?? _queue.indexOf(song);
    } else {
      final existingIndex = _queue.indexWhere((s) => s.id == song.id);
      if (existingIndex >= 0) {
        _currentIndex = existingIndex;
      } else {
        _queue.insert(_currentIndex + 1, song);
        _currentIndex = _queue.indexOf(song);
      }
    }
    if (_isShuffled && _queue.length > 1) {
      final current = _queue[_currentIndex];
      final rest = _queue.where((s) => s.id != current.id).toList()..shuffle();
      _queue = [current, ...rest];
      _currentIndex = 0;
    }
    debugPrint('[Player] Playing: ${song.title}');
    await _engine.open(_track(song));
    _preloadNext();
  }

  void _preloadNext() {
    if (_queue.isEmpty || _currentIndex < 0) return;
    var next = _currentIndex + 1;
    if (next >= _queue.length) {
      if (_repeatMode != PlayerRepeatMode.all) return;
      next = 0;
    }
    unawaited(_engine.preload(_track(_queue[next])));
  }

  Future<void> playAtIndex(int index) async {
    if (index < 0 || index >= _queue.length) return;
    _currentIndex = index;
    debugPrint('[Player] Playing at index $index: ${_queue[index].title}');
    await _engine.open(_track(_queue[index]));
    _preloadNext();
  }

  Future<void> openAt(
    Song song, {
    required List<Song> queue,
    required int index,
    required Duration position,
    required bool autoplay,
  }) async {
    _queue = List.from(queue);
    _currentIndex = index;
    await _engine.open(_track(song), startAt: position, autoplay: autoplay);
    _preloadNext();
  }

  Future<void> setRate(double rate) => _engine.setRate(rate);

  Future<void> setVolume(double volume) => _engine.setVolume(volume);

  Future<void> setSleepTimer(Duration? remaining) =>
      _engine.setSleepTimer(remaining);

  Future<void> setSleepAtTrackEnd(bool enabled) =>
      _engine.setSleepAtTrackEnd(enabled);

  Future<void> play() => _engine.play();
  Future<void> pause() => _engine.pause();
  Future<void> togglePlay() async {
    if (_engine.playing) {
      await _engine.pause();
    } else {
      await _engine.play();
    }
  }

  Future<void> stop() async {
    await _engine.stop();
    _currentIndex = -1;
  }

  Future<void> seek(Duration position) => _engine.seek(position);

  Future<void> next() async {
    if (_queue.isEmpty) return;
    if (_repeatMode == PlayerRepeatMode.all &&
        _currentIndex >= _queue.length - 1) {
      await playAtIndex(0);
    } else if (_currentIndex < _queue.length - 1) {
      await playAtIndex(_currentIndex + 1);
    }
  }

  Future<void> previous() async {
    if (_queue.isEmpty) return;
    if (_engine.position.inSeconds > 3) {
      await _engine.seek(Duration.zero);
    } else if (_currentIndex > 0) {
      await playAtIndex(_currentIndex - 1);
    }
  }

  void setQueue(List<Song> songs, {int startIndex = 0}) {
    _queue = List.from(songs);
    _currentIndex = startIndex.clamp(0, songs.length - 1);
    _preloadNext();
  }

  void clearCurrent() {
    _currentIndex = -1;
  }

  void setEmptyQueue() {
    _queue = [];
    _currentIndex = -1;
  }

  void addToQueue(Song song) {
    _queue.add(song);
    _preloadNext();
  }

  void removeFromQueue(int index) {
    if (index < 0 || index >= _queue.length) return;
    _queue.removeAt(index);
    if (_currentIndex >= _queue.length) {
      _currentIndex = _queue.length - 1;
    }
    _preloadNext();
  }

  void toggleShuffle() {
    _isShuffled = !_isShuffled;
    if (_isShuffled) {
      final current = currentSong;
      _queue.shuffle();
      if (current != null) {
        _currentIndex = _queue.indexOf(current);
      }
    }
    _preloadNext();
  }

  void toggleRepeat() {
    _repeatMode = PlayerRepeatMode
        .values[(_repeatMode.index + 1) % PlayerRepeatMode.values.length];
    _preloadNext();
  }

  Future<void> dispose() => _engine.dispose();
}
