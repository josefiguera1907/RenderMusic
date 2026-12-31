import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/player_provider.dart';
import '../theme/app_theme.dart';

class SleepTimerButton extends StatelessWidget {
  final bool compact;

  const SleepTimerButton({super.key, this.compact = false});

  static String shortLabel(Duration remaining) {
    if (remaining.inHours >= 1) return '${remaining.inHours}h';
    if (remaining.inMinutes >= 1) return '${remaining.inMinutes}m';
    return '${remaining.inSeconds}s';
  }

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerProvider>();
    final remaining = player.sleepRemaining;
    final atEnd = player.sleepAtTrackEnd;
    final active = remaining != null || atEnd;
    final color = active ? AppTheme.green : AppTheme.subtext;

    final badge = !active
        ? null
        : Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            decoration: BoxDecoration(
              color: AppTheme.green,
              borderRadius: BorderRadius.circular(500),
            ),
            child: Text(
              remaining == null
                  ? 'end'
                  : (compact
                        ? shortLabel(remaining)
                        : PlayerProvider.formatSleepRemaining(remaining)),
              style: const TextStyle(
                color: Colors.black,
                fontSize: 9,
                fontWeight: FontWeight.bold,
              ),
            ),
          );

    final Widget icon;
    if (compact) {
      icon = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            active ? Icons.bedtime_rounded : Icons.bedtime_outlined,
            color: color,
            size: 20,
          ),
          ?badge,
        ],
      );
    } else {
      icon = Stack(
        clipBehavior: Clip.none,
        children: [
          Icon(
            active ? Icons.bedtime_rounded : Icons.bedtime_outlined,
            color: color,
            size: 22,
          ),
          if (badge != null) Positioned(left: 14, top: -8, child: badge),
        ],
      );
    }

    return PopupMenuButton<String>(
      tooltip: active ? 'Sleep timer' : 'Set sleep timer',
      color: AppTheme.card,
      position: PopupMenuPosition.over,
      constraints: const BoxConstraints(maxWidth: 300),
      padding: EdgeInsets.zero,
      onSelected: (value) {
        if (value == 'cancel') {
          player.cancelSleepTimer();
        } else if (value == 'end') {
          player.sleepAfterCurrentTrack();
        } else {
          final minutes = int.tryParse(value);
          if (minutes != null) {
            player.startSleepTimer(Duration(minutes: minutes));
          }
        }
      },
      itemBuilder: (context) => [
        if (active) ...[
          PopupMenuItem(
            value: 'cancel',
            child: _Row(
              icon: Icons.cancel_outlined,
              color: AppTheme.green,
              label: remaining != null
                  ? 'Cancel timer · ${PlayerProvider.formatSleepRemaining(remaining)} left'
                  : 'Cancel · pause at end of song',
            ),
          ),
          const PopupMenuDivider(),
        ],
        PopupMenuItem(
          value: 'end',
          child: _Row(
            icon: Icons.skip_next_rounded,
            color: atEnd ? AppTheme.green : AppTheme.subtext,
            label: 'Pause when the current song ends',
          ),
        ),
        const PopupMenuDivider(),
        for (final option in PlayerProvider.sleepTimerOptions)
          PopupMenuItem(
            value: '${option.inMinutes}',
            child: _Row(
              icon: Icons.bedtime_outlined,
              color: AppTheme.subtext,
              label: option.inHours >= 1
                  ? '${option.inHours} hour${option.inHours > 1 ? 's' : ''}'
                  : '${option.inMinutes} minutes',
            ),
          ),
      ],
      child: SizedBox(
        width: compact ? 40 : 48,
        height: compact ? 40 : 48,
        child: Center(child: icon),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;

  const _Row({required this.icon, required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: color, size: 18),
        const SizedBox(width: 10),
        Text(label, style: TextStyle(color: AppTheme.white, fontSize: 14)),
      ],
    );
  }
}
