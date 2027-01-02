import 'dart:async';

import 'package:audio_service/audio_service.dart' show MediaItem;
import 'package:just_audio/just_audio.dart';
import 'package:web/web.dart' as web;

import 'player_engine.dart';

export 'player_engine.dart';

PlayerEngine createPlatformEngine() => WebEngine();

class WebEngine implements PlayerEngine {
  final AudioPlayer _player = AudioPlayer();
  final _completed = StreamController<bool>.broadcast();
  Timer? _sleepTimer;
  bool _sleepAtEnd = false;

  @override
  void Function()? onSkipNext;

  @override
  void Function()? onSkipPrevious;

  WebEngine() {
    _player.playerStateStream.listen((state) {
      if (state.processingState != ProcessingState.completed) return;
      if (_sleepAtEnd) {
        _sleepAtEnd = false;
        _sleepTimer?.cancel();
        _sleepTimer = null;
        _player.pause();
      }
      _completed.add(true);
    });
  }

  @override
  Stream<Duration> get positionStream => _player.positionStream;

  @override
  Stream<Duration?> get durationStream => _player.durationStream;

  @override
  Stream<bool> get playingStream => _player.playingStream;

  @override
  Stream<bool> get completedStream => _completed.stream;

  @override
  Duration get position => _player.position;

  @override
  Duration? get duration => _player.duration;

  @override
  bool get playing => _player.playing;

  @override
  Future<void> open(
    EngineTrack track, {
    Duration startAt = Duration.zero,
    bool autoplay = true,
  }) async {
    if (_preloadedUrl != track.url) _cancelPreload();
    unawaited(_player.stop());
    final art = track.artUrl;
    await _player.setAudioSource(
      AudioSource.uri(
        Uri.parse(track.url),
        tag: MediaItem(
          id: track.id,
          title: track.title,
          artist: track.artist,
          album: track.album,
          artUri: art == null ? null : Uri.parse(art),
          duration: track.duration,
        ),
      ),
      initialPosition: startAt,
    );
    if (autoplay) {
      try {
        await _player.play().timeout(
          const Duration(milliseconds: 500),
          onTimeout: () {},
        );
      } catch (_) {
        // The browser refused to play without a user gesture (after a page
        // reload, for instance): stay paused instead of failing.
        try {
          await _player.pause();
        } catch (_) {}
      }
    } else {
      await _player.pause();
    }
  }

  web.HTMLAudioElement? _preloader;
  String? _preloadedUrl;

  @override
  Future<void> preload(EngineTrack track) async {
    if (_preloadedUrl == track.url) return;
    _preloadedUrl = track.url;
    final el = _preloader ??= _createPreloader();
    el.src = track.url;
    el.load();
  }

  void _cancelPreload() {
    _preloadedUrl = null;
    final el = _preloader;
    if (el == null) return;
    el.removeAttribute('src');
    el.load();
  }

  web.HTMLAudioElement _createPreloader() {
    final el = web.HTMLAudioElement()..preload = 'auto';
    el.onError.listen((_) => _preloadedUrl = null);
    web.document.body?.append(el);
    return el;
  }

  @override
  Future<void> play() => _player.play();

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> stop() => _player.stop();

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> setRate(double rate) => _player.setSpeed(rate);

  @override
  Future<void> setVolume(double volume) => _player.setVolume(volume);

  @override
  Future<void> setSleepTimer(Duration? remaining) async {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    if (remaining == null) return;
    _sleepTimer = Timer(remaining, () {
      _sleepTimer = null;
      _player.pause();
    });
  }

  @override
  Future<void> setSleepAtTrackEnd(bool enabled) async {
    _sleepAtEnd = enabled;
  }

  @override
  Future<void> dispose() async {
    _sleepTimer?.cancel();
    _cancelPreload();
    _preloader?.remove();
    await _player.dispose();
    await _completed.close();
  }
}
