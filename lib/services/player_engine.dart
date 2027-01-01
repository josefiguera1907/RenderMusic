import 'player_engine_stub.dart'
    if (dart.library.io) 'player_engine_native.dart'
    if (dart.library.js_interop) 'player_engine_web.dart';

class EngineTrack {
  final String url;
  final String id;
  final String title;
  final String? artist;
  final String? album;
  final String? artUrl;
  final Duration? duration;

  const EngineTrack({
    required this.url,
    required this.id,
    required this.title,
    this.artist,
    this.album,
    this.artUrl,
    this.duration,
  });
}

abstract class PlayerEngine {
  Stream<Duration> get positionStream;
  Stream<Duration?> get durationStream;
  Stream<bool> get playingStream;
  Stream<bool> get completedStream;

  Duration get position;
  Duration? get duration;
  bool get playing;

  void Function()? onSkipNext;
  void Function()? onSkipPrevious;

  Future<void> open(
    EngineTrack track, {
    Duration startAt = Duration.zero,
    bool autoplay = true,
  });

  /// Asks the engine to buffer [track] in the background so that it starts
  /// instantly when opened later. Engines without support ignore it.
  Future<void> preload(EngineTrack track) async {}

  Future<void> play();
  Future<void> pause();
  Future<void> stop();
  Future<void> seek(Duration position);
  Future<void> setRate(double rate);
  Future<void> setVolume(double volume);
  Future<void> setSleepTimer(Duration? remaining);
  Future<void> setSleepAtTrackEnd(bool enabled);
  Future<void> dispose();
}

PlayerEngine createPlayerEngine() => createPlatformEngine();
