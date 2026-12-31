import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:media_kit/media_kit.dart';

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

PlayerEngine createPlayerEngine() {
  if (Platform.isAndroid) return AudioServiceEngine();
  return MediaKitEngine();
}

class MediaKitEngine implements PlayerEngine {
  final Player _player = Player();
  Timer? _sleepTimer;
  bool _sleepAtEnd = false;

  MediaKitEngine() {
    _player.stream.completed.listen((completed) {
      if (!completed || !_sleepAtEnd) return;
      _sleepAtEnd = false;
      _sleepTimer?.cancel();
      _sleepTimer = null;
      _player.pause();
    });
  }

  @override
  void Function()? onSkipNext;

  @override
  void Function()? onSkipPrevious;

  @override
  Stream<Duration> get positionStream => _player.stream.position;

  @override
  Stream<Duration?> get durationStream =>
      _player.stream.duration.map((d) => d > Duration.zero ? d : null);

  @override
  Stream<bool> get playingStream => _player.stream.playing;

  @override
  Stream<bool> get completedStream => _player.stream.completed;

  @override
  Duration get position => _player.state.position;

  @override
  Duration? get duration {
    final d = _player.state.duration;
    return d > Duration.zero ? d : null;
  }

  @override
  bool get playing => _player.state.playing;

  @override
  Future<void> open(
    EngineTrack track, {
    Duration startAt = Duration.zero,
    bool autoplay = true,
  }) async {
    if (startAt == Duration.zero && autoplay) {
      await _player.open(Media(track.url));
      return;
    }
    await _player.open(Media(track.url), play: false);
    if (startAt > Duration.zero) {
      try {
        await _player.seek(startAt);
      } catch (_) {}
    }
    if (autoplay) {
      await _player.play();
    } else {
      await _player.pause();
    }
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
  Future<void> setRate(double rate) => _player.setRate(rate);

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
  Future<void> dispose() {
    _sleepTimer?.cancel();
    return _player.dispose();
  }
}

class RenderMusicAudioHandler extends BaseAudioHandler {
  final Player _player = Player();
  DateTime _lastEmit = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _sleepTimer;
  bool _sleepAtEnd = false;

  static const List<MediaControl> _controls = [
    MediaControl.skipToPrevious,
    MediaControl.skipToNext,
  ];

  static const Set<MediaAction> _systemActions = {
    MediaAction.seek,
    MediaAction.seekForward,
    MediaAction.seekBackward,
  };

  RenderMusicAudioHandler() {
    _player.stream.playing.listen((_) => _emit(force: true));
    _player.stream.buffering.listen((_) => _emit(force: true));
    _player.stream.position.listen((_) => _emit());
    _player.stream.duration.listen((d) {
      final item = mediaItem.value;
      if (item != null && item.duration == null && d > Duration.zero) {
        mediaItem.add(item.copyWith(duration: d));
        _emit(force: true);
      }
    });
    _player.stream.completed.listen((completed) {
      if (!completed) return;
      if (_sleepAtEnd) {
        _sleepAtEnd = false;
        _sleepTimer?.cancel();
        _sleepTimer = null;
        _player.pause();
      }
      playbackState.add(
        playbackState.value.copyWith(
          processingState: AudioProcessingState.completed,
          playing: false,
        ),
      );
    });
  }

  void _emit({bool force = false}) {
    final now = DateTime.now();
    if (!force && now.difference(_lastEmit).inMilliseconds < 400) return;
    _lastEmit = now;
    final buffering = _player.state.buffering;
    playbackState.add(
      playbackState.value.copyWith(
        controls: _controls,
        systemActions: _systemActions,
        processingState: buffering
            ? AudioProcessingState.buffering
            : AudioProcessingState.ready,
        playing: _player.state.playing,
        updatePosition: _player.state.position,
      ),
    );
  }

  Future<void> _open(Map<String, dynamic> extras) async {
    final url = extras['url'] as String;
    final duration = Duration(
      milliseconds: (extras['durationMs'] as num?)?.toInt() ?? 0,
    );
    final art = extras['art'] as String?;
    mediaItem.add(
      MediaItem(
        id: (extras['id'] as String?) ?? url,
        title: (extras['title'] as String?) ?? '',
        artist: extras['artist'] as String?,
        album: extras['album'] as String?,
        artUri: art == null ? null : Uri.parse(art),
        duration: duration > Duration.zero ? duration : null,
      ),
    );
    playbackState.add(
      playbackState.value.copyWith(
        processingState: AudioProcessingState.loading,
        playing: false,
        updatePosition: Duration.zero,
      ),
    );
    await _player.open(Media(url), play: false);
    final startMs = (extras['positionMs'] as num?)?.toInt() ?? 0;
    if (startMs > 0) {
      try {
        await _player.seek(Duration(milliseconds: startMs));
      } catch (_) {}
    }
    if (extras['autoplay'] == true) {
      await _player.play();
    } else {
      await _player.pause();
    }
    _emit(force: true);
  }

  @override
  Future<void> customAction(String name, [Map<String, dynamic>? extras]) async {
    switch (name) {
      case 'open':
        await _open(extras ?? const {});
      case 'rate':
        await _player.setRate((extras?['rate'] as num?)?.toDouble() ?? 1.0);
      case 'volume':
        await _player.setVolume(
          (extras?['volume'] as num?)?.toDouble() ?? 100.0,
        );
      case 'sleepTimer':
        _sleepTimer?.cancel();
        _sleepTimer = null;
        final ms = (extras?['ms'] as num?)?.toInt();
        if (ms != null && ms > 0) {
          _sleepTimer = Timer(Duration(milliseconds: ms), () {
            _sleepTimer = null;
            _player.pause();
            _emit(force: true);
          });
        }
      case 'sleepAtEnd':
        _sleepAtEnd = extras?['enabled'] == true;
      default:
        await super.customAction(name, extras);
    }
  }

  @override
  Future<void> play() async {
    await _player.play();
    _emit(force: true);
  }

  @override
  Future<void> pause() async {
    await _player.pause();
    _emit(force: true);
  }

  @override
  Future<void> stop() async {
    await _player.stop();
    _emit(force: true);
  }

  @override
  Future<void> seek(Duration position) async {
    await _player.seek(position);
    _emit(force: true);
  }

  @override
  Future<void> skipToNext() async {
    customState.add({'action': 'next'});
  }

  @override
  Future<void> skipToPrevious() async {
    customState.add({'action': 'previous'});
  }
}

class AudioServiceEngine implements PlayerEngine {
  final _position = StreamController<Duration>.broadcast();
  final _duration = StreamController<Duration?>.broadcast();
  final _playing = StreamController<bool>.broadcast();
  final _completed = StreamController<bool>.broadcast();

  late final Future<AudioHandler> _ready;
  final List<StreamSubscription<dynamic>> _subs = [];
  Timer? _ticker;
  PlaybackState? _state;
  Duration _lastPosition = Duration.zero;
  Duration? _lastDuration;
  bool _lastPlaying = false;

  @override
  void Function()? onSkipNext;

  @override
  void Function()? onSkipPrevious;

  AudioServiceEngine() {
    _ready =
        AudioService.init(
          builder: () {
            MediaKit.ensureInitialized();
            return RenderMusicAudioHandler();
          },
          config: const AudioServiceConfig(
            androidNotificationChannelId: 'com.rendermusic.subsonic.playback',
            androidNotificationChannelName: 'RenderMusic',
            androidNotificationChannelDescription:
                'RenderMusic playback controls',
            androidNotificationIcon: 'drawable/ic_stat_music',
            androidStopForegroundOnPause: true,
          ),
        ).then((handler) {
          _wire(handler);
          return handler;
        });
  }

  void _wire(AudioHandler handler) {
    _subs.add(
      handler.playbackState.listen((state) {
        _state = state;
        if (state.playing != _lastPlaying) {
          _lastPlaying = state.playing;
          _playing.add(state.playing);
          _syncTicker();
        }
        if (state.processingState == AudioProcessingState.completed) {
          _completed.add(true);
        }
        if (!state.playing) {
          _lastPosition = state.position;
          _position.add(_lastPosition);
        }
      }),
    );
    _subs.add(
      handler.mediaItem.listen((item) {
        final duration = item?.duration;
        if (duration != _lastDuration) {
          _lastDuration = duration;
          _duration.add(duration);
        }
      }),
    );
    _subs.add(
      handler.customState.listen((event) {
        if (event is Map && event['action'] == 'next') onSkipNext?.call();
        if (event is Map && event['action'] == 'previous') {
          onSkipPrevious?.call();
        }
      }),
    );
  }

  void _syncTicker() {
    if (_lastPlaying && _ticker == null) {
      _ticker = Timer.periodic(const Duration(milliseconds: 250), (_) {
        final state = _state;
        if (state == null || !state.playing) return;
        _lastPosition = state.position;
        _position.add(_lastPosition);
      });
    } else if (!_lastPlaying && _ticker != null) {
      _ticker?.cancel();
      _ticker = null;
    }
  }

  Future<AudioHandler> _handler() => _ready;

  @override
  Stream<Duration> get positionStream => _position.stream;

  @override
  Stream<Duration?> get durationStream => _duration.stream;

  @override
  Stream<bool> get playingStream => _playing.stream;

  @override
  Stream<bool> get completedStream => _completed.stream;

  @override
  Duration get position {
    final state = _state;
    if (state != null && state.playing) return state.position;
    return _lastPosition;
  }

  @override
  Duration? get duration => _lastDuration;

  @override
  bool get playing => _lastPlaying;

  @override
  Future<void> open(
    EngineTrack track, {
    Duration startAt = Duration.zero,
    bool autoplay = true,
  }) async {
    final handler = await _handler();
    await handler.customAction('open', {
      'url': track.url,
      'id': track.id,
      'title': track.title,
      'artist': track.artist,
      'album': track.album,
      'art': track.artUrl,
      'durationMs': track.duration?.inMilliseconds ?? 0,
      'positionMs': startAt.inMilliseconds,
      'autoplay': autoplay,
    });
  }

  @override
  Future<void> play() async => (await _handler()).play();

  @override
  Future<void> pause() async => (await _handler()).pause();

  @override
  Future<void> stop() async {
    await (await _handler()).stop();
    _lastPosition = Duration.zero;
    _position.add(Duration.zero);
  }

  @override
  Future<void> seek(Duration position) async {
    await (await _handler()).seek(position);
    _lastPosition = position;
    _position.add(position);
  }

  @override
  Future<void> setRate(double rate) async {
    await (await _handler()).customAction('rate', {'rate': rate});
  }

  @override
  Future<void> setVolume(double volume) async {
    await (await _handler()).customAction('volume', {'volume': volume});
  }

  @override
  Future<void> setSleepTimer(Duration? remaining) async {
    await (await _handler()).customAction('sleepTimer', {
      'ms': remaining?.inMilliseconds,
    });
  }

  @override
  Future<void> setSleepAtTrackEnd(bool enabled) async {
    await (await _handler()).customAction('sleepAtEnd', {'enabled': enabled});
  }

  @override
  Future<void> dispose() async {
    _ticker?.cancel();
    for (final sub in _subs) {
      await sub.cancel();
    }
    await _position.close();
    await _duration.close();
    await _playing.close();
    await _completed.close();
  }
}
