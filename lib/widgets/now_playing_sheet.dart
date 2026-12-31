import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/song.dart';
import '../providers/auth_provider.dart';
import '../providers/player_provider.dart';
import '../services/audio_player_service.dart';
import '../theme/app_theme.dart';
import 'add_to_playlist_dialog.dart';
import 'jam_button.dart';
import 'sleep_timer_button.dart';

Future<void> showNowPlayingSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: false,
    backgroundColor: Colors.transparent,
    constraints: const BoxConstraints(maxWidth: double.infinity),
    barrierColor: Colors.black.withAlpha(150),
    builder: (_) => const NowPlayingSheet(),
  );
}

class NowPlayingSheet extends StatelessWidget {
  const NowPlayingSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final height = media.size.height - media.padding.top - 12;
    final player = context.watch<PlayerProvider>();
    final auth = context.watch<AuthProvider>();
    final song = player.currentSong;
    final coverUrl = song != null && song.coverArtId != null && auth.api != null
        ? auth.api!.getCoverArtUrl(song.coverArtId, size: 600)
        : '';

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.pop(context),
      },
      child: SizedBox(
        height: height,
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: AppTheme.black,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (coverUrl.isNotEmpty)
                ImageFiltered(
                  imageFilter: ImageFilter.blur(sigmaX: 40, sigmaY: 40),
                  child: Image.network(
                    coverUrl,
                    fit: BoxFit.cover,
                    gaplessPlayback: true,
                    errorBuilder: (a, b, c) => const SizedBox.shrink(),
                  ),
                ),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      AppTheme.black.withAlpha(200),
                      AppTheme.black.withAlpha(160),
                      AppTheme.black.withAlpha(235),
                    ],
                    stops: const [0.0, 0.35, 1.0],
                  ),
                ),
              ),
              SafeArea(
                bottom: false,
                child: Column(
                  children: [
                    _Header(song: song),
                    Expanded(
                      child: song == null
                          ? Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.music_note_rounded,
                                    color: AppTheme.subtext,
                                    size: 64,
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    'No track playing',
                                    style: TextStyle(color: AppTheme.subtext),
                                  ),
                                ],
                              ),
                            )
                          : _Body(song: song, coverUrl: coverUrl),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  final Song? song;

  const _Header({required this.song});

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 720;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
      child: Row(
        children: [
          if (!wide)
            Container(
              decoration: BoxDecoration(
                color: AppTheme.black.withAlpha(140),
                shape: BoxShape.circle,
              ),
              child: IconButton(
                icon: Icon(
                  Icons.keyboard_arrow_down_rounded,
                  color: AppTheme.white,
                  size: 28,
                ),
                tooltip: 'Close',
                onPressed: () => Navigator.pop(context),
              ),
            ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Now playing',
                  style: TextStyle(
                    color: AppTheme.subtext,
                    fontSize: 11,
                    letterSpacing: 1.2,
                  ),
                ),
                if (song?.album != null)
                  Text(
                    song!.album!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: AppTheme.light, fontSize: 13),
                  ),
              ],
            ),
          ),
          if (song != null)
            IconButton(
              icon: Icon(Icons.playlist_add_rounded, color: AppTheme.white),
              tooltip: 'Add to playlist',
              onPressed: () => showAddToPlaylistDialog(context, song!),
            ),
          if (wide) ...[
            const SizedBox(width: 4),
            Container(
              decoration: BoxDecoration(
                color: AppTheme.black.withAlpha(140),
                shape: BoxShape.circle,
              ),
              child: IconButton(
                icon: Icon(
                  Icons.close_rounded,
                  color: AppTheme.white,
                  size: 22,
                ),
                tooltip: 'Close (Esc)',
                onPressed: () => Navigator.pop(context),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Body extends StatelessWidget {
  final Song song;
  final String coverUrl;

  const _Body({required this.song, required this.coverUrl});

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerProvider>();
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 720;
        final cover = _Cover(coverUrl: coverUrl);
        final controls = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              song.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: AppTheme.white,
                fontSize: wide ? 30 : 22,
                fontWeight: FontWeight.bold,
                height: 1.15,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              [song.artist, song.album].whereType<String>().join(' • '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: AppTheme.light, fontSize: 15),
            ),
            const SizedBox(height: 20),
            _SeekBar(player: player),
            const SizedBox(height: 8),
            _Controls(player: player, wide: wide),
            const SizedBox(height: 4),
            _SecondaryRow(player: player, song: song, showVolume: wide),
          ],
        );
        final queue = _UpNext(player: player);

        if (wide) {
          final coverSize = math.min(constraints.maxHeight - 16, 420.0);
          return Padding(
            padding: const EdgeInsets.fromLTRB(40, 0, 40, 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 420,
                  child: Center(
                    child: SizedBox.square(dimension: coverSize, child: cover),
                  ),
                ),
                const SizedBox(width: 48),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.only(top: 8),
                    children: [controls, const SizedBox(height: 24), queue],
                  ),
                ),
              ],
            ),
          );
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
          children: [
            cover,
            const SizedBox(height: 28),
            controls,
            const SizedBox(height: 28),
            queue,
          ],
        );
      },
    );
  }
}

class _Cover extends StatelessWidget {
  final String coverUrl;

  const _Cover({required this.coverUrl});

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: AppTheme.card,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withAlpha(120),
              blurRadius: 28,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: coverUrl.isNotEmpty
            ? Image.network(
                coverUrl,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                errorBuilder: (a, b, c) => Icon(
                  Icons.music_note_rounded,
                  color: AppTheme.subtext,
                  size: 64,
                ),
              )
            : Icon(Icons.music_note_rounded, color: AppTheme.subtext, size: 64),
      ),
    );
  }
}

class _SeekBar extends StatefulWidget {
  final PlayerProvider player;

  const _SeekBar({required this.player});

  @override
  State<_SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends State<_SeekBar> {
  double? _drag;

  @override
  Widget build(BuildContext context) {
    final duration = widget.player.duration;
    final total = duration?.inMilliseconds ?? 0;
    final position = widget.player.position.inMilliseconds;
    final value =
        _drag ?? (total > 0 ? (position / total).clamp(0.0, 1.0) : 0.0);
    return Row(
      children: [
        Text(
          _format(
            _drag == null
                ? widget.player.position
                : Duration(milliseconds: (_drag! * total).round()),
          ),
          style: TextStyle(color: AppTheme.subtext, fontSize: 12),
        ),
        Expanded(
          child: Slider(
            value: value,
            onChanged: total > 0 ? (v) => setState(() => _drag = v) : null,
            onChangeEnd: total > 0
                ? (v) {
                    widget.player.seek(
                      Duration(milliseconds: (v * total).round()),
                    );
                    setState(() => _drag = null);
                  }
                : null,
          ),
        ),
        Text(
          _format(duration ?? Duration.zero),
          style: TextStyle(color: AppTheme.subtext, fontSize: 12),
        ),
      ],
    );
  }

  static String _format(Duration d) {
    final min = d.inMinutes.toString().padLeft(2, '0');
    final sec = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$min:$sec';
  }
}

class _Controls extends StatelessWidget {
  final PlayerProvider player;
  final bool wide;

  const _Controls({required this.player, required this.wide});

  @override
  Widget build(BuildContext context) {
    final isPlaying = player.isPlaying;
    final row = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _IconBox(
          size: 44,
          tooltip: 'Shuffle',
          icon: Icons.shuffle_rounded,
          iconSize: 22,
          color: player.isShuffled ? AppTheme.green : AppTheme.subtext,
          onPressed: player.toggleShuffle,
        ),
        const SizedBox(width: 8),
        _IconBox(
          size: 52,
          tooltip: 'Previous',
          icon: Icons.skip_previous_rounded,
          iconSize: 36,
          color: AppTheme.white,
          onPressed: player.previous,
        ),
        const SizedBox(width: 16),
        Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppTheme.white,
          ),
          child: IconButton(
            icon: Icon(
              isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
              color: AppTheme.black,
              size: 44,
            ),
            onPressed: player.togglePlay,
            padding: EdgeInsets.zero,
          ),
        ),
        const SizedBox(width: 16),
        _IconBox(
          size: 52,
          tooltip: 'Next',
          icon: Icons.skip_next_rounded,
          iconSize: 36,
          color: AppTheme.white,
          onPressed: player.next,
        ),
        const SizedBox(width: 8),
        _IconBox(
          size: 44,
          tooltip: player.repeatMode == PlayerRepeatMode.one
              ? 'Repeat one'
              : player.repeatMode == PlayerRepeatMode.all
              ? 'Repeat all'
              : 'Repeat off',
          icon: player.repeatMode == PlayerRepeatMode.one
              ? Icons.repeat_one_rounded
              : Icons.repeat_rounded,
          iconSize: 22,
          color: player.repeatMode == PlayerRepeatMode.off
              ? AppTheme.subtext
              : AppTheme.green,
          onPressed: player.toggleRepeat,
        ),
      ],
    );
    if (wide) {
      return Align(alignment: Alignment.centerLeft, child: row);
    }
    return Center(
      child: FittedBox(fit: BoxFit.scaleDown, child: row),
    );
  }
}

class _IconBox extends StatelessWidget {
  final double size;
  final double iconSize;
  final IconData icon;
  final Color color;
  final String tooltip;
  final VoidCallback onPressed;

  const _IconBox({
    required this.size,
    required this.iconSize,
    required this.icon,
    required this.color,
    required this.tooltip,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: IconButton(
        icon: Icon(icon, color: color, size: iconSize),
        tooltip: tooltip,
        onPressed: onPressed,
        padding: EdgeInsets.zero,
      ),
    );
  }
}

class _SecondaryRow extends StatelessWidget {
  final PlayerProvider player;
  final Song song;
  final bool showVolume;

  const _SecondaryRow({
    required this.player,
    required this.song,
    required this.showVolume,
  });

  @override
  Widget build(BuildContext context) {
    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SleepTimerButton(compact: true),
        const SizedBox(width: 8),
        const JamButton(),
      ],
    );
    if (!showVolume) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: FittedBox(fit: BoxFit.scaleDown, child: actions),
        ),
      );
    }
    return Row(
      children: [
        actions,
        const Spacer(),
        Icon(Icons.volume_up_rounded, color: AppTheme.subtext, size: 18),
        SizedBox(
          width: 120,
          child: Slider(value: player.volume, onChanged: player.setVolume),
        ),
        const SizedBox(width: 8),
      ],
    );
  }
}

class _UpNext extends StatelessWidget {
  final PlayerProvider player;

  const _UpNext({required this.player});

  @override
  Widget build(BuildContext context) {
    final queue = player.queue;
    final current = player.currentIndex;
    final start = current + 1;
    final upcoming = start < queue.length
        ? queue.sublist(start, queue.length)
        : const <Song>[];
    if (upcoming.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Up next · ${upcoming.length} song${upcoming.length == 1 ? '' : 's'}',
          style: TextStyle(
            color: AppTheme.subtext,
            fontSize: 12,
            letterSpacing: 1,
          ),
        ),
        const SizedBox(height: 8),
        for (final (offset, entry) in upcoming.indexed)
          _QueueTile(
            song: entry,
            onTap: () => player.playAtIndex(start + offset),
            onRemove: () => player.removeFromQueue(start + offset),
          ),
      ],
    );
  }
}

class _QueueTile extends StatelessWidget {
  final Song song;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  const _QueueTile({
    required this.song,
    required this.onTap,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final coverUrl = song.coverArtId != null && auth.api != null
        ? auth.api!.getCoverArtUrl(song.coverArtId)
        : '';
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      hoverColor: AppTheme.hover,
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(4),
          color: AppTheme.card,
        ),
        clipBehavior: Clip.antiAlias,
        child: coverUrl.isNotEmpty
            ? Image.network(
                coverUrl,
                fit: BoxFit.cover,
                errorBuilder: (a, b, c) => Icon(
                  Icons.music_note_rounded,
                  color: AppTheme.subtext,
                  size: 20,
                ),
              )
            : Icon(Icons.music_note_rounded, color: AppTheme.subtext, size: 20),
      ),
      title: Text(
        song.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: AppTheme.white, fontSize: 14),
      ),
      subtitle: Text(
        song.artist,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: AppTheme.subtext, fontSize: 12),
      ),
      trailing: IconButton(
        icon: Icon(Icons.close_rounded, color: AppTheme.subtext, size: 18),
        tooltip: 'Remove from queue',
        onPressed: onRemove,
      ),
      onTap: onTap,
    );
  }
}
