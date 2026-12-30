import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/song.dart';
import '../services/audio_player_service.dart';

class PlayerProvider extends ChangeNotifier {
  final AudioPlayerService _service = AudioPlayerService();
  Song? _currentSong;
  List<Song> _queue = [];
  int _currentIndex = -1;
  bool _isPlaying = false;
  Duration _position = Duration.zero;
  Duration? _duration;
  double _volume = 1.0;
  bool _isShuffled = false;
  PlayerRepeatMode _repeatMode = PlayerRepeatMode.off;
  String? _sourcePlaylistId;
  String? _sourcePlaylistName;
  StreamSubscription? _positionSub;
  StreamSubscription? _playingSub;
  StreamSubscription? _completionSub;

  AudioPlayerService get service => _service;
  Song? get currentSong => _currentSong;
  List<Song> get queue => _queue;
  int get currentIndex => _currentIndex;
  bool get isPlaying => _isPlaying;
  Duration get position => _position;
  Duration? get duration => _duration;
  double get volume => _volume;
  bool get isShuffled => _isShuffled;
  PlayerRepeatMode get repeatMode => _repeatMode;
  String? get sourcePlaylistId => _sourcePlaylistId;
  String? get sourcePlaylistName => _sourcePlaylistName;

  PlayerProvider() {
    _positionSub = _service.positionStream.listen((pos) {
      _position = pos;
      notifyListeners();
    });
    _playingSub = _service.playingStream.listen((playing) {
      _isPlaying = playing;
      _currentSong = _service.currentSong;
      _currentIndex = _service.currentIndex;
      _queue = _service.queue;
      _duration = _service.duration;
      notifyListeners();
    });
    _completionSub = _service.player.stream.completed.listen((completed) {
      if (!completed) return;
      debugPrint('[PlayerProvider] Track completed');
      if (_service.repeatMode == PlayerRepeatMode.one &&
          _service.currentIndex >= 0) {
        playAtIndex(_service.currentIndex);
      } else {
        next();
      }
    });
  }

  void configurePlayer({required String baseUrl, required String authParams}) {
    _service.configure(baseUrl: baseUrl, authParams: authParams);
  }

  Future<void> playSong(
    Song song, {
    List<Song>? queue,
    int? index,
    String? sourcePlaylistId,
    String? sourcePlaylistName,
  }) async {
    await _service.playSong(song, queue: queue, index: index);
    _currentSong = _service.currentSong;
    _queue = _service.queue;
    _currentIndex = _service.currentIndex;
    _duration = _service.duration;
    _sourcePlaylistId = sourcePlaylistId;
    _sourcePlaylistName = sourcePlaylistName;
    notifyListeners();
  }

  Future<void> playAtIndex(int index) async {
    await _service.playAtIndex(index);
    notifyListeners();
  }

  Future<void> togglePlay() async {
    await _service.togglePlay();
    notifyListeners();
  }

  Future<void> next() async {
    await _service.next();
    notifyListeners();
  }

  Future<void> previous() async {
    await _service.previous();
    notifyListeners();
  }

  Future<void> seek(Duration position) async {
    await _service.seek(position);
    notifyListeners();
  }

  void setVolume(double volume) {
    _volume = volume;
    _service.player.setVolume(volume * 100);
    notifyListeners();
  }

  void toggleShuffle() {
    _service.toggleShuffle();
    _isShuffled = _service.isShuffled;
    _queue = _service.queue;
    _currentIndex = _service.currentIndex;
    notifyListeners();
  }

  void toggleRepeat() {
    _service.toggleRepeat();
    _repeatMode = _service.repeatMode;
    notifyListeners();
  }

  void addToQueue(Song song) {
    _service.addToQueue(song);
    _queue = _service.queue;
    notifyListeners();
  }

  void removeFromQueue(int index) {
    _service.removeFromQueue(index);
    _queue = _service.queue;
    _currentIndex = _service.currentIndex;
    notifyListeners();
  }

  @override
  void dispose() {
    _positionSub?.cancel();
    _playingSub?.cancel();
    _completionSub?.cancel();
    _service.dispose();
    super.dispose();
  }
}
