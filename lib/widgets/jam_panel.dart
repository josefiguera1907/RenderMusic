import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';
import '../providers/jam_provider.dart';
import '../providers/player_provider.dart';
import '../theme/app_theme.dart';

Future<void> showJamPanel(BuildContext context) {
  return showDialog<void>(context: context, builder: (_) => const JamPanel());
}

class JamPanel extends StatefulWidget {
  const JamPanel({super.key});

  @override
  State<JamPanel> createState() => _JamPanelState();
}

class _JamPanelState extends State<JamPanel> {
  final _linkController = TextEditingController();
  String? _address;
  String? _copied;

  @override
  void dispose() {
    _linkController.dispose();
    super.dispose();
  }

  Future<void> _start(
    JamProvider jam,
    AuthProvider auth, {
    bool viaRelay = false,
  }) async {
    final player = context.read<PlayerProvider>();
    await jam.startJam(
      player,
      userName: auth.config?.username ?? 'Host',
      serverUrl: auth.config?.url ?? '',
      viaRelay: viaRelay,
    );
    if (viaRelay) return;
    final addresses = await JamProvider.localAddresses();
    if (mounted) setState(() => _address = addresses.firstOrNull);
  }

  Future<void> _join(JamProvider jam, AuthProvider auth) async {
    final player = context.read<PlayerProvider>();
    await jam.joinJam(
      _linkController.text,
      player,
      userName: auth.config?.username ?? 'Guest',
      serverUrl: auth.config?.url ?? '',
    );
    if (mounted && jam.error == null) _linkController.clear();
  }

  Future<void> _copy(String link) async {
    await Clipboard.setData(ClipboardData(text: link));
    if (!mounted) return;
    setState(() => _copied = link);
    Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    final jam = context.watch<JamProvider>();
    final auth = context.watch<AuthProvider>();
    final active = jam.isActive;

    return AlertDialog(
      backgroundColor: AppTheme.card,
      title: Row(
        children: [
          Icon(Icons.speaker_group_rounded, color: AppTheme.green, size: 26),
          const SizedBox(width: 10),
          Text('Jam', style: TextStyle(color: AppTheme.white)),
          const SizedBox(width: 12),
          if (active) _RoleChip(jam: jam),
        ],
      ),
      content: SizedBox(
        width: 580,
        height: 600,
        child: !active
            ? _StartOrJoin(
                controller: _linkController,
                error: jam.error,
                notice: jam.notice,
                onStart: () => _start(jam, auth),
                onStartRelay: () => _start(jam, auth, viaRelay: true),
                onJoin: () => _join(jam, auth),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (jam.isHost)
                    _HostSection(
                      jam: jam,
                      address: _address,
                      copied: _copied,
                      onAddress: (a) => setState(() => _address = a),
                      onCopy: _copy,
                    )
                  else
                    _GuestSection(jam: jam),
                  const SizedBox(height: 12),
                  _Members(jam: jam),
                  const SizedBox(height: 12),
                  Expanded(child: _JamQueue(jam: jam)),
                  const SizedBox(height: 8),
                  _Reactions(jam: jam),
                ],
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text('Close', style: TextStyle(color: AppTheme.subtext)),
        ),
        if (active)
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              jam.leave();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade600,
              foregroundColor: AppTheme.white,
            ),
            child: Text(jam.isHost ? 'End Jam' : 'Leave Jam'),
          ),
      ],
    );
  }
}

class _RoleChip extends StatelessWidget {
  final JamProvider jam;
  const _RoleChip({required this.jam});

  @override
  Widget build(BuildContext context) {
    final label = jam.isHost ? 'Hosting' : 'Listening';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: AppTheme.green.withAlpha(40),
        borderRadius: BorderRadius.circular(500),
        border: Border.all(color: AppTheme.green),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.circle, size: 8, color: AppTheme.green),
          const SizedBox(width: 6),
          Text(
            '$label · ${jam.state.members.length}',
            style: TextStyle(color: AppTheme.white, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _StartOrJoin extends StatelessWidget {
  final TextEditingController controller;
  final String? error;
  final String? notice;
  final VoidCallback onStart;
  final VoidCallback onStartRelay;
  final VoidCallback onJoin;

  const _StartOrJoin({
    required this.controller,
    required this.error,
    required this.notice,
    required this.onStart,
    required this.onStartRelay,
    required this.onJoin,
  });

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Listen together in sync with other users of this server. '
            'Everyone hears the same song at the same time and can add '
            'songs to the shared queue.',
            style: TextStyle(color: AppTheme.light, fontSize: 14, height: 1.4),
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: onStartRelay,
              icon: Icon(Icons.public_rounded, size: 18),
              label: Text('Start a Jam over the internet'),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Your current queue becomes the shared queue. Anyone with the '
            'link can join from anywhere, including from the web version.',
            style: TextStyle(color: AppTheme.subtext, fontSize: 12),
          ),
          if (!kIsWeb) ...[
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: onStart,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.white,
                ),
                icon: Icon(Icons.lan_rounded, size: 18),
                label: Text('Start a Jam on my network'),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Same Wi-Fi or Tailscale network only: guests connect straight '
              'to this computer.',
              style: TextStyle(color: AppTheme.subtext, fontSize: 12),
            ),
          ],
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 18),
            child: Row(
              children: [
                Expanded(child: Divider(color: AppTheme.hover)),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    'or join one',
                    style: TextStyle(color: AppTheme.subtext, fontSize: 12),
                  ),
                ),
                Expanded(child: Divider(color: AppTheme.hover)),
              ],
            ),
          ),
          TextField(
            controller: controller,
            style: TextStyle(color: AppTheme.white),
            decoration: InputDecoration(
              labelText: 'Jam link',
              hintText: 'rendermusic://jam?r=...',
              prefixIcon: Icon(Icons.link_rounded, color: AppTheme.subtext),
            ),
            onSubmitted: (_) => onJoin(),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: OutlinedButton.icon(
              onPressed: onJoin,
              icon: Icon(Icons.login_rounded, size: 18),
              label: Text('Join'),
              style: OutlinedButton.styleFrom(foregroundColor: AppTheme.white),
            ),
          ),
          if (error != null) ...[
            const SizedBox(height: 12),
            Text(
              error!,
              style: TextStyle(color: Colors.red.shade400, fontSize: 13),
            ),
          ],
          if (notice != null) ...[
            const SizedBox(height: 12),
            Text(
              notice!,
              style: TextStyle(color: Colors.orange.shade400, fontSize: 13),
            ),
          ],
        ],
      ),
    );
  }
}

class _HostSection extends StatefulWidget {
  final JamProvider jam;
  final String? address;
  final String? copied;
  final ValueChanged<String> onAddress;
  final Future<void> Function(String link) onCopy;

  const _HostSection({
    required this.jam,
    required this.address,
    required this.copied,
    required this.onAddress,
    required this.onCopy,
  });

  @override
  State<_HostSection> createState() => _HostSectionState();
}

class _HostSectionState extends State<_HostSection> {
  List<String> _addresses = [];

  @override
  void initState() {
    super.initState();
    if (widget.jam.isRelay) return;
    JamProvider.localAddresses().then((list) {
      if (mounted) {
        setState(() => _addresses = list);
        if (widget.address == null && list.isNotEmpty) {
          widget.onAddress(list.first);
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final jam = widget.jam;
    final relay = jam.isRelay;
    final address = widget.address ?? _addresses.firstOrNull;
    final link = relay
        ? (jam.inviteLink ?? '')
        : (address == null ? '' : jam.linkFor(address));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Invite link',
          style: TextStyle(color: AppTheme.subtext, fontSize: 12),
        ),
        const SizedBox(height: 6),
        _LinkField(
          link: link,
          placeholder: relay ? '' : 'Detecting address…',
          copied: widget.copied,
          onCopy: widget.onCopy,
        ),
        if (!relay && _addresses.length > 1) ...[
          const SizedBox(height: 8),
          SizedBox(
            width: 260,
            child: DropdownButton<String>(
              value: address,
              dropdownColor: AppTheme.card,
              isExpanded: true,
              style: TextStyle(color: AppTheme.white, fontSize: 13),
              underline: const SizedBox.shrink(),
              items: [
                for (final a in _addresses)
                  DropdownMenuItem(
                    value: a,
                    child: Text(_label(a), overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (value) {
                if (value != null) widget.onAddress(value);
              },
            ),
          ),
        ],
        const SizedBox(height: 8),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          title: Text(
            'Everyone can control playback',
            style: TextStyle(color: AppTheme.white, fontSize: 13),
          ),
          value: jam.state.everyoneControls,
          activeTrackColor: AppTheme.green,
          onChanged: jam.setEveryoneControls,
        ),
        Text(
          relay
              ? 'Anyone with the link can join from anywhere, including from '
                    'the web version.'
              : Platform.isAndroid
              ? 'Others on the same Wi-Fi network can join with this link.'
              : 'If nobody can connect, allow RenderMusic in the Windows '
                    'firewall (private networks).',
          style: TextStyle(color: AppTheme.subtext, fontSize: 11),
        ),
      ],
    );
  }

  String _label(String address) {
    if (address.startsWith('100.')) return '$address  (Tailscale)';
    return address;
  }
}

/// The invite link with its copy button; [placeholder] shows while it is empty.
class _LinkField extends StatelessWidget {
  final String link;
  final String placeholder;
  final String? copied;
  final Future<void> Function(String link) onCopy;

  const _LinkField({
    required this.link,
    required this.placeholder,
    required this.copied,
    required this.onCopy,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppTheme.hover,
              borderRadius: BorderRadius.circular(8),
            ),
            child: SelectableText(
              link.isEmpty ? placeholder : link,
              style: TextStyle(
                color: AppTheme.white,
                fontSize: 12,
                fontFamily: 'monospace',
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        IconButton(
          tooltip: 'Copy link',
          icon: Icon(
            copied == link ? Icons.check_rounded : Icons.copy_rounded,
            color: copied == link ? AppTheme.green : AppTheme.white,
          ),
          onPressed: link.isEmpty ? null : () => onCopy(link),
        ),
      ],
    );
  }
}

class _GuestSection extends StatelessWidget {
  final JamProvider jam;
  const _GuestSection({required this.jam});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Listening with ${jam.state.member(jam.state.hostId)?.name ?? 'the host'}',
          style: TextStyle(color: AppTheme.light, fontSize: 14),
        ),
        if (jam.notice != null || jam.error != null) ...[
          const SizedBox(height: 6),
          Text(
            jam.error ?? jam.notice!,
            style: TextStyle(
              color: jam.error != null
                  ? Colors.red.shade400
                  : Colors.orange.shade400,
              fontSize: 12,
            ),
          ),
        ],
        if (!jam.canControl) ...[
          const SizedBox(height: 6),
          Text(
            'Only the host controls playback here; you can still add songs.',
            style: TextStyle(color: AppTheme.subtext, fontSize: 12),
          ),
        ],
      ],
    );
  }
}

class _Members extends StatelessWidget {
  final JamProvider jam;
  const _Members({required this.jam});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final member in jam.state.members)
          Container(
            padding: const EdgeInsets.only(left: 4, right: 10),
            decoration: BoxDecoration(
              color: AppTheme.hover,
              borderRadius: BorderRadius.circular(500),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircleAvatar(
                  radius: 12,
                  backgroundColor: member.host ? AppTheme.green : AppTheme.dark,
                  child: Text(
                    member.name.isNotEmpty ? member.name[0].toUpperCase() : '?',
                    style: TextStyle(
                      color: member.host ? Colors.black : AppTheme.white,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  member.name,
                  style: TextStyle(color: AppTheme.white, fontSize: 13),
                ),
                if (member.host)
                  Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: Icon(
                      Icons.workspace_premium_rounded,
                      size: 14,
                      color: AppTheme.green,
                    ),
                  ),
                if (jam.isHost && !member.host)
                  IconButton(
                    tooltip: 'Remove from Jam',
                    icon: Icon(
                      Icons.close_rounded,
                      size: 16,
                      color: AppTheme.subtext,
                    ),
                    onPressed: () => jam.kick(member.id),
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _JamQueue extends StatelessWidget {
  final JamProvider jam;
  const _JamQueue({required this.jam});

  @override
  Widget build(BuildContext context) {
    final state = jam.state;
    if (state.queue.isEmpty) {
      return Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppTheme.dark,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          'Shared queue is empty. Add songs from the library.',
          style: TextStyle(color: AppTheme.subtext, fontSize: 13),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Shared queue',
          style: TextStyle(color: AppTheme.subtext, fontSize: 12),
        ),
        const SizedBox(height: 6),
        Expanded(
          child: ListView.builder(
            itemCount: state.queue.length,
            itemBuilder: (context, index) {
              final entry = state.queue[index];
              final current = index == state.currentIndex;
              final mine = jam.addedByMe(entry);
              return ListTile(
                dense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                tileColor: current ? AppTheme.green.withAlpha(30) : null,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6),
                ),
                leading: Icon(
                  current ? Icons.graphic_eq_rounded : Icons.music_note_rounded,
                  size: 20,
                  color: current ? AppTheme.green : AppTheme.subtext,
                ),
                title: Text(
                  entry.song.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: AppTheme.white, fontSize: 13),
                ),
                subtitle: Text(
                  '${entry.song.artist} · added by ${jam.memberName(entry.addedBy)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: AppTheme.subtext, fontSize: 11),
                ),
                trailing: (mine || jam.isHost)
                    ? IconButton(
                        tooltip: 'Remove',
                        icon: Icon(
                          Icons.remove_circle_outline_rounded,
                          size: 18,
                          color: AppTheme.subtext,
                        ),
                        onPressed: () => jam.requestRemove(index),
                      )
                    : null,
                onTap: current ? null : () => jam.requestPlay(index),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _Reactions extends StatelessWidget {
  final JamProvider jam;
  const _Reactions({required this.jam});

  @override
  Widget build(BuildContext context) {
    final recent = jam.liveReactions;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            for (final emoji in JamProvider.reactionEmoji)
              ActionChip(
                label: Text(emoji, style: TextStyle(fontSize: 18)),
                backgroundColor: AppTheme.hover,
                onPressed: () => jam.react(emoji),
              ),
          ],
        ),
        if (recent.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              '${recent.first.emoji}  ${recent.first.from}',
              style: TextStyle(color: AppTheme.light, fontSize: 12),
            ),
          ),
      ],
    );
  }
}
