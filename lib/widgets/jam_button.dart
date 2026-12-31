import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/jam_provider.dart';
import '../theme/app_theme.dart';
import 'jam_panel.dart';

class JamButton extends StatefulWidget {
  const JamButton({super.key});

  @override
  State<JamButton> createState() => _JamButtonState();
}

class _JamButtonState extends State<JamButton> {
  Timer? _timer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final jam = context.watch<JamProvider>();
    _timer?.cancel();
    if (jam.isActive) {
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final jam = context.watch<JamProvider>();
    final active = jam.isActive;
    final members = jam.state.members.length;
    final reaction = jam.liveReactions.firstOrNull;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 250),
          transitionBuilder: (child, animation) =>
              FadeTransition(opacity: animation, child: child),
          child: reaction == null
              ? const SizedBox(width: 0, height: 0)
              : SizedBox(
                  width: 44,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        reaction.emoji,
                        style: const TextStyle(fontSize: 18),
                      ),
                      Text(
                        reaction.from,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: AppTheme.subtext, fontSize: 9),
                      ),
                    ],
                  ),
                ),
        ),
        Stack(
          alignment: Alignment.center,
          children: [
            IconButton(
              tooltip: active ? 'Jam' : 'Start a Jam',
              icon: Icon(
                Icons.speaker_group_rounded,
                color: active ? AppTheme.green : AppTheme.subtext,
                size: 24,
              ),
              onPressed: () => showJamPanel(context),
            ),
            if (active)
              Positioned(
                right: 4,
                top: 4,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.green,
                    borderRadius: BorderRadius.circular(500),
                  ),
                  child: Text(
                    '$members',
                    style: TextStyle(
                      color: Colors.black,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
