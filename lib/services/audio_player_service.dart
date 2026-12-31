import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';

import '../models/song.dart';

enum PlayerRepeatMode { off, all, one }

class AudioPlayerService {
  late final Player _player;
  List<Song> _queue = [];
  int _currentIndex = -1;
  bool _isShuffled = false;
  PlayerRepeatMode _repeatMode = PlayerRepeatMode.off;
  String _baseUrl = '';
  String _authParams = '';

  AudioPlayerService() {
    _player = Player();
  }

  Player get player => _player;
  List<Song> get queue => _queue;
  int get currentIndex => _currentIndex;
  Song? get currentSong => _currentIndex >= 0 && _currentIndex < _queue.length
      ? _queue[_currentIndex]
      : null;
  bool get isShuffled => _isShuffled;
  PlayerRepeatMode get repeatMode => _repeatMode;

  Stream<Duration> get positionStream => _player.stream.position;
  Stream<Duration?> get durationStream =>
      _player.stream.duration.map((d) => d > Duration.zero ? d : null);
  Stream<bool> get playingStream => _player.stream.playing;

  Duration get position => _player.state.position;
  Duration? get duration {
    final d = _player.state.duration;
    return d > Duration.zero ? d : null;
  }

  bool get playing => _player.state.playing;

  void configure({required String baseUrl, required String authParams}) {
    _baseUrl = baseUrl.replaceAll(RegExp(r'/+$'), '');
    _authParams = authParams;
  }

  String _streamUrl(String songId) {
    return '$_baseUrl/rest/stream?id=$songId&$_authParams';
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
    await _player.open(Media(_streamUrl(song.id)));
  }

  Future<void> playAtIndex(int index) async {
    if (index < 0 || index >= _queue.length) return;
    _currentIndex = index;
    debugPrint('[Player] Playing at index $index: ${_queue[index].title}');
    await _player.open(Media(_streamUrl(_queue[index].id)));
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
    await _player.open(Media(_streamUrl(song.id)), play: false);
    if (position > Duration.zero) {
      try {
        await _player.seek(position);
      } catch (_) {}
    }
    if (autoplay) {
      await _player.play();
    } else {
      await _player.pause();
    }
  }

  Future<void> setRate(double rate) => _player.setRate(rate);

  Future<void> play() async => _player.play();
  Future<void> pause() async => _player.pause();
  Future<void> togglePlay() async {
    if (_player.state.playing) {
      await _player.pause();
    } else {
      await _player.play();
    }
  }

  Future<void> stop() async {
    await _player.stop();
    _currentIndex = -1;
  }

  Future<void> seek(Duration position) async => _player.seek(position);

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
    if (_player.state.position.inSeconds > 3) {
      await _player.seek(Duration.zero);
    } else if (_currentIndex > 0) {
      await playAtIndex(_currentIndex - 1);
    }
  }

  void setQueue(List<Song> songs, {int startIndex = 0}) {
    _queue = List.from(songs);
    _currentIndex = startIndex.clamp(0, songs.length - 1);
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
  }

  void removeFromQueue(int index) {
    if (index < 0 || index >= _queue.length) return;
    _queue.removeAt(index);
    if (_currentIndex >= _queue.length) {
      _currentIndex = _queue.length - 1;
    }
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
  }

  void toggleRepeat() {
    _repeatMode = PlayerRepeatMode
        .values[(_repeatMode.index + 1) % PlayerRepeatMode.values.length];
  }

  Future<void> dispose() async {
    await _player.dispose();
  }
}
