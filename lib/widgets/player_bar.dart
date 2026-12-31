import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../theme/app_theme.dart';
import '../providers/player_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/library_provider.dart';
import '../services/audio_player_service.dart';
import '../models/song.dart';
import 'add_to_playlist_dialog.dart';
import 'jam_button.dart';

enum _PlayerSongOption { addToPlaylist, removeFromPlaylist }

class PlayerBar extends StatefulWidget {
  const PlayerBar({super.key});

  @override
  State<PlayerBar> createState() => _PlayerBarState();
}

class _PlayerBarState extends State<PlayerBar> {
  Duration _position = Duration.zero;
  Duration? _duration;
  bool _isPlaying = false;
  Song? _currentSong;

  StreamSubscription? _posSub;
  StreamSubscription? _playingSub;
  StreamSubscription? _durSub;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _posSub?.cancel();
    _playingSub?.cancel();
    _durSub?.cancel();

    final player = context.read<PlayerProvider>();
    final svc = player.service;

    _posSub = svc.positionStream.listen((pos) {
      if (mounted) setState(() => _position = pos);
    });
    _durSub = svc.durationStream.listen((dur) {
      if (mounted) setState(() => _duration = dur);
    });
    _playingSub = svc.playingStream.listen((playing) {
      if (mounted) {
        setState(() {
          _isPlaying = playing;
          _currentSong = svc.currentSong;
        });
      }
    });
  }

  @override
  void dispose() {
    _posSub?.cancel();
    _playingSub?.cancel();
    _durSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<PlayerProvider>(
      builder: (context, player, _) {
        // Sync non-stream state from provider (queue changes, etc.)
        final song = player.currentSong ?? _currentSong;

        return LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 900;

            return Container(
              height: 90,
              color: AppTheme.dark,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  // Song info
                  Expanded(
                    flex: compact ? 4 : 3,
                    child: song != null
                        ? _SongInfo(song: song)
                        : Center(
                            child: Text(
                              'No track playing',
                              style: TextStyle(
                                color: AppTheme.subtext,
                                fontSize: 13,
                              ),
                            ),
                          ),
                  ),

                  // Controls
                  Expanded(
                    flex: 4,
                    child: _PlayerControls(
                      player: player,
                      isPlaying: _isPlaying,
                      position: _position,
                      duration: _duration,
                      isShuffled: player.isShuffled,
                      repeatMode: player.repeatMode,
                      compact: compact,
                    ),
                  ),

                  // Volume and Jam
                  if (!compact)
                    Expanded(
                      flex: 2,
                      child: Row(
                        children: [
                          Expanded(child: _VolumeControl(player: player)),
                          const JamButton(),
                        ],
                      ),
                    )
                  else
                    const JamButton(),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _SongInfo extends StatelessWidget {
  final Song song;
  const _SongInfo({required this.song});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final coverUrl = song.coverArtId != null && auth.api != null
        ? auth.api!.getCoverArtUrl(song.coverArtId)
        : '';

    return Row(
      children: [
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(4),
            color: AppTheme.card,
          ),
          child: coverUrl.isNotEmpty
              ? ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: Image.network(
                    coverUrl,
                    fit: BoxFit.cover,
                    gaplessPlayback: true,
                    errorBuilder: (a, b, c) => Icon(
                      Icons.music_note_rounded,
                      color: AppTheme.subtext,
                      size: 28,
                    ),
                  ),
                )
              : Icon(
                  Icons.music_note_rounded,
                  color: AppTheme.subtext,
                  size: 28,
                ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                song.title,
                style: TextStyle(color: AppTheme.white, fontSize: 14),
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              Text(
                song.artist,
                style: TextStyle(color: AppTheme.subtext, fontSize: 12),
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
        const SizedBox(width: 4),
        _SongOptionsMenu(song: song),
      ],
    );
  }
}

class _SongOptionsMenu extends StatelessWidget {
  final Song song;
  const _SongOptionsMenu({required this.song});

  @override
  Widget build(BuildContext context) {
    final player = context.read<PlayerProvider>();
    final library = context.read<LibraryProvider>();
    final messenger = ScaffoldMessenger.of(context);

    final sourceId = player.sourcePlaylistId;
    final inSourcePlaylist =
        sourceId != null &&
        (library
                .getCachedPlaylistSongs(sourceId)
                ?.any((s) => s.id == song.id) ??
            false);

    return PopupMenuButton<_PlayerSongOption>(
      icon: Icon(Icons.more_vert_rounded, color: AppTheme.subtext, size: 22),
      tooltip: 'Song options',
      color: AppTheme.card,
      onSelected: (option) {
        switch (option) {
          case _PlayerSongOption.addToPlaylist:
            showAddToPlaylistDialog(context, song);
            break;
          case _PlayerSongOption.removeFromPlaylist:
            _removeFromPlaylist(context, player, library, messenger);
            break;
        }
      },
      itemBuilder: (context) => [
        PopupMenuItem(
          value: _PlayerSongOption.addToPlaylist,
          child: const _MenuRow(
            icon: Icons.playlist_add_rounded,
            label: 'Add to playlist',
          ),
        ),
        if (inSourcePlaylist)
          PopupMenuItem(
            value: _PlayerSongOption.removeFromPlaylist,
            child: _MenuRow(
              icon: Icons.playlist_remove_rounded,
              label: 'Remove from playlist',
            ),
          ),
      ],
    );
  }

  Future<void> _removeFromPlaylist(
    BuildContext context,
    PlayerProvider player,
    LibraryProvider library,
    ScaffoldMessengerState messenger,
  ) async {
    final sourceId = player.sourcePlaylistId;
    final sourceName = player.sourcePlaylistName;
    if (sourceId == null) return;
    final ok = await library.removeFromPlaylist(sourceId, song.id);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Removed "${song.title}" from "${sourceName ?? 'playlist'}"'
              : 'Could not remove song from playlist',
        ),
        backgroundColor: ok ? AppTheme.greenDark : Colors.red.shade700,
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  final IconData icon;
  final String label;
  const _MenuRow({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: AppTheme.white, size: 18),
        const SizedBox(width: 12),
        Text(label, style: TextStyle(color: AppTheme.white, fontSize: 14)),
      ],
    );
  }
}

class _PlayerControls extends StatelessWidget {
  final PlayerProvider player;
  final bool isPlaying;
  final Duration position;
  final Duration? duration;
  final bool isShuffled;
  final PlayerRepeatMode repeatMode;
  final bool compact;

  const _PlayerControls({
    required this.player,
    required this.isPlaying,
    required this.position,
    required this.duration,
    required this.isShuffled,
    required this.repeatMode,
    required this.compact,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (!compact) ...[
              IconButton(
                icon: Icon(
                  Icons.shuffle_rounded,
                  color: isShuffled ? AppTheme.green : AppTheme.subtext,
                  size: 20,
                ),
                onPressed: () => player.toggleShuffle(),
                tooltip: 'Shuffle',
              ),
              const SizedBox(width: 8),
            ],
            IconButton(
              icon: Icon(
                Icons.skip_previous_rounded,
                color: AppTheme.white,
                size: 28,
              ),
              onPressed: () => player.previous(),
              tooltip: 'Previous',
            ),
            const SizedBox(width: 4),
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppTheme.white,
              ),
              child: IconButton(
                icon: Icon(
                  isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  color: AppTheme.black,
                  size: 24,
                ),
                onPressed: () => player.togglePlay(),
                padding: EdgeInsets.zero,
              ),
            ),
            const SizedBox(width: 4),
            IconButton(
              icon: Icon(
                Icons.skip_next_rounded,
                color: AppTheme.white,
                size: 28,
              ),
              onPressed: () => player.next(),
              tooltip: 'Next',
            ),
            if (!compact) ...[
              const SizedBox(width: 8),
              IconButton(
                icon: Icon(
                  repeatMode == PlayerRepeatMode.one
                      ? Icons.repeat_one_rounded
                      : Icons.repeat_rounded,
                  color: repeatMode == PlayerRepeatMode.off
                      ? AppTheme.subtext
                      : AppTheme.green,
                  size: 20,
                ),
                onPressed: () => player.toggleRepeat(),
                tooltip: _repeatTooltip(repeatMode),
              ),
            ],
          ],
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Row(
            children: [
              Text(
                _formatDuration(position),
                style: TextStyle(color: AppTheme.subtext, fontSize: 11),
              ),
              Expanded(
                child: Slider(
                  value: duration != null && duration!.inMilliseconds > 0
                      ? position.inMilliseconds / duration!.inMilliseconds
                      : 0.0,
                  onChanged: (value) {
                    if (duration != null) {
                      final pos = Duration(
                        milliseconds: (value * duration!.inMilliseconds)
                            .round(),
                      );
                      player.seek(pos);
                    }
                  },
                ),
              ),
              Text(
                _formatDuration(duration ?? Duration.zero),
                style: TextStyle(color: AppTheme.subtext, fontSize: 11),
              ),
            ],
          ),
        ),
      ],
    );
  }

  String _formatDuration(Duration d) {
    final min = d.inMinutes.toString().padLeft(2, '0');
    final sec = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$min:$sec';
  }

  String _repeatTooltip(PlayerRepeatMode mode) {
    switch (mode) {
      case PlayerRepeatMode.off:
        return 'Repeat off';
      case PlayerRepeatMode.all:
        return 'Repeat all';
      case PlayerRepeatMode.one:
        return 'Repeat one';
    }
  }
}

class _VolumeControl extends StatelessWidget {
  final PlayerProvider player;
  const _VolumeControl({required this.player});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Icon(Icons.volume_up_rounded, color: AppTheme.subtext, size: 18),
        SizedBox(
          width: 100,
          child: Slider(
            value: player.volume,
            onChanged: (value) => player.setVolume(value),
          ),
        ),
      ],
    );
  }
}
