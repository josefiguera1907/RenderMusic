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
  DateTime? _positionAt;
  double _playbackRate = 1;
  Duration? _duration;
  double _volume = 1.0;
  bool _isShuffled = false;
  PlayerRepeatMode _repeatMode = PlayerRepeatMode.off;
  String? _sourcePlaylistId;
  String? _sourcePlaylistName;
  StreamSubscription? _positionSub;
  StreamSubscription? _playingSub;
  StreamSubscription? _durationSub;
  StreamSubscription? _completionSub;
  static const List<Duration> sleepTimerOptions = [
    Duration(minutes: 5),
    Duration(minutes: 10),
    Duration(minutes: 15),
    Duration(minutes: 30),
    Duration(minutes: 60),
  ];
  DateTime? _sleepDeadline;
  Duration? _sleepRemaining;
  bool _sleepAtTrackEnd = false;
  Timer? _sleepTick;
  void Function(String action, [Object? arg])? _jamControl;
  bool _jamAutoAdvance = true;

  AudioPlayerService get service => _service;
  Song? get currentSong => _currentSong;
  List<Song> get queue => _queue;
  int get currentIndex => _currentIndex;
  bool get isPlaying => _isPlaying;
  Duration get position {
    if (!_isPlaying) return _position;
    final at = _positionAt;
    if (at == null) return _position;
    final elapsed = DateTime.now().difference(at);
    if (elapsed > const Duration(seconds: 1)) return _position;
    final result = _position + elapsed * _playbackRate;
    final duration = _duration;
    return (duration != null && result > duration) ? duration : result;
  }

  void _stampPosition(Duration position) {
    _position = position;
    _positionAt = DateTime.now();
  }

  Duration? get duration => _duration;
  double get volume => _volume;
  bool get isShuffled => _isShuffled;
  PlayerRepeatMode get repeatMode => _repeatMode;
  String? get sourcePlaylistId => _sourcePlaylistId;
  String? get sourcePlaylistName => _sourcePlaylistName;

  Duration? get sleepRemaining => _sleepRemaining;
  bool get sleepAtTrackEnd => _sleepAtTrackEnd;
  bool get hasSleepTimer => _sleepRemaining != null || _sleepAtTrackEnd;

  static String formatSleepRemaining(Duration remaining) {
    final total = remaining.inSeconds;
    if (total < 0) return '0:00';
    final hours = total ~/ 3600;
    final minutes = (total % 3600) ~/ 60;
    final seconds = total % 60;
    final mm = minutes.toString().padLeft(2, '0');
    final ss = seconds.toString().padLeft(2, '0');
    return hours > 0 ? '$hours:$mm:$ss' : '$mm:$ss';
  }

  void startSleepTimer(Duration duration) {
    _clearSleepTimer();
    _sleepDeadline = DateTime.now().add(duration);
    _sleepRemaining = duration;
    _service.setSleepAtTrackEnd(false);
    _service.setSleepTimer(duration);
    _sleepTick = Timer.periodic(const Duration(seconds: 1), (_) {
      final deadline = _sleepDeadline;
      if (deadline == null) return;
      final left = deadline.difference(DateTime.now());
      if (left <= Duration.zero) {
        _clearSleepTimer();
        _service.pause();
        _isPlaying = false;
      } else {
        _sleepRemaining = left;
      }
      notifyListeners();
    });
    notifyListeners();
  }

  void sleepAfterCurrentTrack() {
    _clearSleepTimer();
    _sleepAtTrackEnd = true;
    _service.setSleepTimer(null);
    _service.setSleepAtTrackEnd(true);
    notifyListeners();
  }

  void cancelSleepTimer() {
    _clearSleepTimer();
    _service.setSleepTimer(null);
    _service.setSleepAtTrackEnd(false);
    notifyListeners();
  }

  void _clearSleepTimer() {
    _sleepTick?.cancel();
    _sleepTick = null;
    _sleepDeadline = null;
    _sleepRemaining = null;
    _sleepAtTrackEnd = false;
  }

  bool get isJamControlled => _jamControl != null;

  static const Duration _openTimeout = Duration(seconds: 5);
  static const Duration _seekTimeout = Duration(seconds: 3);
  static const Duration _shortTimeout = Duration(milliseconds: 1500);

  static void _ignoreTimeout() {}

  set jamControl(void Function(String action, [Object? arg])? handler) {
    _jamControl = handler;
    notifyListeners();
  }

  /// Guests let the host decide what plays next when a track ends.
  set jamAutoAdvance(bool value) => _jamAutoAdvance = value;

  bool _redirect(String action, [Object? arg]) {
    final handler = _jamControl;
    if (handler == null) return false;
    handler(action, arg);
    return true;
  }

  Future<void> openJamSong(
    Song song, {
    required List<Song> queue,
    required int index,
    required Duration position,
    required bool autoplay,
  }) async {
    await _service
        .openAt(
          song,
          queue: queue,
          index: index,
          position: position,
          autoplay: autoplay,
        )
        .timeout(_openTimeout, onTimeout: _ignoreTimeout);
    _currentSong = _service.currentSong;
    _queue = _service.queue;
    _currentIndex = _service.currentIndex;
    _duration = _service.duration;
    _isPlaying = _service.playing;
    _stampPosition(position);
    notifyListeners();
  }

  Future<void> playJam() async {
    await _service.play().timeout(_shortTimeout, onTimeout: _ignoreTimeout);
    _isPlaying = _service.playing;
    _stampPosition(_service.position);
    notifyListeners();
  }

  Future<void> pauseJam() async {
    await _service.pause().timeout(_shortTimeout, onTimeout: _ignoreTimeout);
    _isPlaying = _service.playing;
    _stampPosition(_service.position);
    notifyListeners();
  }

  Future<void> seekJam(Duration position) async {
    await _service
        .seek(position)
        .timeout(_seekTimeout, onTimeout: _ignoreTimeout);
    _stampPosition(position);
    notifyListeners();
  }

  Future<void> setJamRate(double rate) async {
    _stampPosition(position);
    _playbackRate = rate;
    await _service
        .setRate(rate)
        .timeout(_shortTimeout, onTimeout: _ignoreTimeout);
  }

  void setJamQueue(List<Song> songs, int currentIndex) {
    if (songs.isEmpty) {
      _service.setEmptyQueue();
    } else {
      _service.setQueue(
        songs,
        startIndex: currentIndex.clamp(0, songs.length - 1),
      );
      if (currentIndex < 0) _service.clearCurrent();
    }
    _queue = _service.queue;
    _currentIndex = _service.currentIndex;
    notifyListeners();
  }

  Future<void> stopJam() async {
    await _service.stop();
    _currentSong = null;
    _currentIndex = -1;
    _isPlaying = false;
    notifyListeners();
  }

  PlayerProvider() {
    _service.engine.onSkipNext = () => next();
    _service.engine.onSkipPrevious = () => previous();
    _positionSub = _service.positionStream.listen((pos) {
      _stampPosition(pos);
      notifyListeners();
    });
    _durationSub = _service.durationStream.listen((duration) {
      _duration = duration;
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
    _completionSub = _service.completedStream.listen((completed) async {
      if (!completed) return;
      final jam = _jamControl != null;
      if (jam && !_jamAutoAdvance) return;
      if (_sleepAtTrackEnd) {
        _clearSleepTimer();
        await _service.pause();
        _isPlaying = false;
        notifyListeners();
        return;
      }
      if (jam) {
        unawaited(next());
        return;
      }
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
    if (_redirect('playSong', (song, queue, index))) return;
    await playSongLocal(
      song,
      queue: queue,
      index: index,
      sourcePlaylistId: sourcePlaylistId,
      sourcePlaylistName: sourcePlaylistName,
    );
  }

  Future<void> playSongLocal(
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
    if (_redirect('togglePlay')) return;
    await _service.togglePlay();
    notifyListeners();
  }

  Future<void> next() async {
    if (_redirect('next')) return;
    await _service.next();
    notifyListeners();
  }

  Future<void> previous() async {
    if (_redirect('previous')) return;
    await _service.previous();
    notifyListeners();
  }

  Future<void> seek(Duration position) async {
    if (_redirect('seek', position)) return;
    await _service.seek(position);
    notifyListeners();
  }

  void setVolume(double volume) {
    _volume = volume;
    _service.setVolume(volume * 100);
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

  void enqueueLocal(Song song) {
    _service.addToQueue(song);
    _queue = _service.queue;
    notifyListeners();
  }

  void removeFromQueueLocal(int index) {
    _service.removeFromQueue(index);
    _queue = _service.queue;
    _currentIndex = _service.currentIndex;
    notifyListeners();
  }

  void addToQueue(Song song) {
    if (_redirect('enqueue', song)) return;
    _service.addToQueue(song);
    _queue = _service.queue;
    notifyListeners();
  }

  void removeFromQueue(int index) {
    if (_redirect('remove', index)) return;
    _service.removeFromQueue(index);
    _queue = _service.queue;
    _currentIndex = _service.currentIndex;
    notifyListeners();
  }

  @override
  void dispose() {
    _sleepTick?.cancel();
    _positionSub?.cancel();
    _durationSub?.cancel();
    _playingSub?.cancel();
    _completionSub?.cancel();
    _service.dispose();
    super.dispose();
  }
}
