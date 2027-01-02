import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../theme/app_theme.dart';
import '../models/ssh_config.dart';
import '../providers/auth_provider.dart';
import '../providers/download_provider.dart';
import '../providers/library_provider.dart';
import '../services/ytdl_service.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  static const String packageInfoVersion = '1.0.5';

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryProvider>();
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Settings',
            style: TextStyle(
              color: AppTheme.white,
              fontSize: 24,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 24),

          // Server section
          _Section(title: 'Server'),
          const SizedBox(height: 12),
          Consumer<AuthProvider>(
            builder: (context, auth, _) {
              return _SettingsCard(
                children: [
                  _SettingRow(
                    label: 'Server URL',
                    value: auth.config?.url ?? 'Not connected',
                  ),
                  Divider(color: AppTheme.card, height: 1),
                  _SettingRow(
                    label: 'Username',
                    value: auth.config?.username ?? '-',
                  ),
                  Divider(color: AppTheme.card, height: 1),
                  _SettingRow(
                    label: 'Status',
                    value: auth.isConnected ? 'Connected' : 'Disconnected',
                    valueColor: auth.isConnected ? AppTheme.green : Colors.red,
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 24),

          // Actions
          _Section(title: 'Actions'),
          const SizedBox(height: 12),
          Consumer<AuthProvider>(
            builder: (context, auth, _) {
              return Wrap(
                spacing: 12,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (auth.isAdmin)
                    ElevatedButton.icon(
                      onPressed: library.isScanning
                          ? null
                          : () => _refreshLibrary(context),
                      icon: Icon(Icons.refresh_rounded, size: 18),
                      label: Text(
                        library.isScanning ? 'Scanning...' : 'Refresh Library',
                      ),
                    ),
                  OutlinedButton.icon(
                    onPressed: () {
                      _showDisconnectDialog(context);
                    },
                    icon: Icon(Icons.logout_rounded, size: 18),
                    label: Text('Disconnect'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.red,
                      side: BorderSide(color: Colors.red),
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 24),

          // YouTube to Server
          _Section(title: 'YouTube to Server'),
          const SizedBox(height: 12),
          const _YoutubeSection(),
          const SizedBox(height: 32),

          // About
          _Section(title: 'About'),
          const SizedBox(height: 12),
          _SettingsCard(
            children: [
              _SettingRow(label: 'App', value: 'RenderMusic Client'),
              Divider(color: AppTheme.card, height: 1),
              _SettingRow(label: 'Version', value: packageInfoVersion),
              Divider(color: AppTheme.card, height: 1),
              _SettingRow(
                label: 'Compatible with',
                value: 'Subsonic / Navidrome',
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _refreshLibrary(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final library = context.read<LibraryProvider>();
    final ok = await library.scan();
    messenger.showSnackBar(
      SnackBar(
        backgroundColor: ok ? AppTheme.green : Colors.red,
        content: Text(
          ok
              ? 'Full rescan complete (${library.lastScanType ?? 'unknown'}). Library refreshed.'
              : library.error ?? 'Could not refresh library',
        ),
      ),
    );
  }

  void _showDisconnectDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTheme.card,
        title: Text('Disconnect', style: TextStyle(color: AppTheme.white)),
        content: Text(
          'Are you sure you want to disconnect from the server?',
          style: TextStyle(color: AppTheme.light),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              context.read<AuthProvider>().disconnect();
              Navigator.pop(context);
            },
            child: Text('Disconnect', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  final String title;
  const _Section({required this.title});

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: TextStyle(
        color: AppTheme.white,
        fontSize: 16,
        fontWeight: FontWeight.w600,
      ),
    );
  }
}

class _SettingsCard extends StatelessWidget {
  final List<Widget> children;
  const _SettingsCard({required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.card,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(children: children),
    );
  }
}

class _SettingRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;
  final Widget? trailing;

  const _SettingRow({
    required this.label,
    required this.value,
    this.valueColor,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Text(label, style: TextStyle(color: AppTheme.subtext, fontSize: 14)),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                color: valueColor ?? AppTheme.white,
                fontSize: 14,
              ),
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 8), trailing!],
        ],
      ),
    );
  }
}

class _YoutubeSection extends StatefulWidget {
  const _YoutubeSection();

  @override
  State<_YoutubeSection> createState() => _YoutubeSectionState();
}

class _YoutubeSectionState extends State<_YoutubeSection> {
  final _urlController = TextEditingController();

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  Future<void> _start({bool force = false}) async {
    final url = _urlController.text.trim();
    if (url.isEmpty) return;
    final download = context.read<DownloadProvider>();
    final auth = context.read<AuthProvider>();
    final uploaded = await download.start(url, library: auth.api, force: force);
    if (!mounted || uploaded.isEmpty) return;

    final library = context.read<LibraryProvider>();
    var message =
        'Uploaded ${uploaded.length} file(s) to ${download.sshConfig.remoteDir}';
    if (auth.isAdmin) {
      final ok = await library.scan();
      if (!mounted) return;
      message = ok
          ? '$message. Library refreshed.'
          : '$message. Library scan failed.';
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(backgroundColor: AppTheme.green, content: Text(message)),
    );
  }

  Future<void> _editDestination() async {
    final download = context.read<DownloadProvider>();
    final config = await showDialog<SshConfig>(
      context: context,
      builder: (_) => _SshConfigDialog(initial: download.sshConfig),
    );
    if (config != null) await download.saveSshConfig(config);
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<DownloadProvider>(
      builder: (context, download, _) {
        final stage = download.stage;
        final busy = download.isBusy;
        final tools = download.tools;
        final toolsReady = tools != null && tools.hasFfmpeg;
        final hasResult = download.status.isNotEmpty || download.log.isNotEmpty;
        final namingExample = YtdlService.namingOptions
            .firstWhere((n) => n.value == download.naming)
            .example;

        final IconData stageIcon;
        final Color stageColor;
        if (download.error != null) {
          stageIcon = Icons.error_outline_rounded;
          stageColor = Colors.red.shade400;
        } else if (download.blocked != null) {
          stageIcon = Icons.block_rounded;
          stageColor = Colors.orange.shade400;
        } else if (stage == DownloadStage.uploading) {
          stageIcon = Icons.upload_rounded;
          stageColor = AppTheme.green;
        } else if (stage == DownloadStage.downloading) {
          stageIcon = Icons.download_rounded;
          stageColor = AppTheme.green;
        } else {
          stageIcon = Icons.check_circle_outline_rounded;
          stageColor = AppTheme.green;
        }

        return _SettingsCard(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final narrow = constraints.maxWidth < 520;
                      final urlField = TextField(
                        controller: _urlController,
                        enabled: !busy,
                        style: TextStyle(color: AppTheme.white),
                        decoration: InputDecoration(
                          labelText: 'YouTube URL',
                          hintText: 'https://www.youtube.com/watch?v=...',
                          prefixIcon: Icon(
                            Icons.link_rounded,
                            color: AppTheme.subtext,
                          ),
                        ),
                        keyboardType: TextInputType.url,
                        onSubmitted: (_) {
                          if (!busy) _start();
                        },
                      );
                      final quality = Tooltip(
                        message: 'MP3 bitrate',
                        child: DropdownButton<String>(
                          value: download.audioQuality,
                          dropdownColor: AppTheme.card,
                          style: TextStyle(color: AppTheme.white, fontSize: 14),
                          underline: const SizedBox.shrink(),
                          items: [
                            for (final q in DownloadProvider.qualities)
                              DropdownMenuItem(value: q, child: Text('$q MP3')),
                          ],
                          onChanged: busy
                              ? null
                              : (value) {
                                  if (value != null) {
                                    download.setAudioQuality(value);
                                  }
                                },
                        ),
                      );
                      final naming = Tooltip(
                        message: 'How the MP3 file is named',
                        child: DropdownButton<YtdlNaming>(
                          value: download.naming,
                          dropdownColor: AppTheme.card,
                          style: TextStyle(color: AppTheme.white, fontSize: 14),
                          underline: const SizedBox.shrink(),
                          items: [
                            for (final n in YtdlService.namingOptions)
                              DropdownMenuItem(
                                value: n.value,
                                child: Text(n.label),
                              ),
                          ],
                          onChanged: busy
                              ? null
                              : (value) {
                                  if (value != null) {
                                    download.setNaming(value);
                                  }
                                },
                        ),
                      );
                      if (narrow) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            urlField,
                            const SizedBox(height: 12),
                            Row(children: [quality, const Spacer(), naming]),
                          ],
                        );
                      }
                      return Row(
                        children: [
                          Expanded(child: urlField),
                          const SizedBox(width: 12),
                          quality,
                          const SizedBox(width: 12),
                          naming,
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      ElevatedButton.icon(
                        onPressed: busy || !toolsReady ? null : _start,
                        icon: Icon(Icons.download_rounded, size: 18),
                        label: Text(busy ? 'Working...' : 'Download & upload'),
                      ),
                      if (stage == DownloadStage.downloading)
                        OutlinedButton.icon(
                          onPressed: download.cancel,
                          icon: Icon(Icons.close_rounded, size: 18),
                          label: Text('Cancel'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.red,
                            side: BorderSide(color: Colors.red),
                          ),
                        ),
                      Text(
                        'File name: $namingExample.mp3',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: AppTheme.subtext, fontSize: 12),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 24,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _ToggleSwitch(
                        icon: Icons.image_rounded,
                        label: 'Cover art',
                        tooltip:
                            'Embed cover art inside the MP3: the original album '
                            'cover from YouTube Music when available, otherwise '
                            'the video thumbnail',
                        value: download.embedCover,
                        onChanged: busy ? null : download.setEmbedCover,
                      ),
                      _ToggleSwitch(
                        icon: Icons.library_music_rounded,
                        label: 'YouTube Music tags',
                        tooltip:
                            'Look up the song in the YouTube Music catalog to '
                            'fill the title, artist and album when the video '
                            'does not provide them (adds a few seconds)',
                        value: download.musicTags,
                        onChanged: busy ? null : download.setMusicTags,
                      ),
                      _ToggleSwitch(
                        icon: Icons.playlist_add_check_rounded,
                        label: 'Skip duplicates',
                        tooltip:
                            'Do not download or upload a song that is already '
                            'in your library or on the server',
                        value: download.skipDuplicates,
                        onChanged: busy ? null : download.setSkipDuplicates,
                      ),
                    ],
                  ),
                  if (busy || hasResult) ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Icon(stageIcon, size: 16, color: stageColor),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            download.status,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: AppTheme.light,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (busy) ...[
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: download.progress,
                          minHeight: 4,
                          backgroundColor: AppTheme.hover,
                        ),
                      ),
                    ],
                  ],
                  if (download.blocked != null) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            download.blocked!,
                            style: TextStyle(
                              color: Colors.orange.shade400,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        TextButton.icon(
                          onPressed: busy ? null : () => _start(force: true),
                          icon: Icon(Icons.download_done_rounded, size: 16),
                          label: Text('Download anyway'),
                        ),
                      ],
                    ),
                  ],
                  if (download.error != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      download.error!,
                      style: TextStyle(
                        color: Colors.red.shade400,
                        fontSize: 13,
                      ),
                    ),
                  ],
                  if (download.log.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      childrenPadding: const EdgeInsets.only(bottom: 8),
                      dense: true,
                      expandedCrossAxisAlignment: CrossAxisAlignment.start,
                      collapsedIconColor: AppTheme.subtext,
                      iconColor: AppTheme.white,
                      title: Text(
                        'Log (${download.log.length})',
                        style: TextStyle(color: AppTheme.subtext, fontSize: 13),
                      ),
                      children: [
                        SelectableText(
                          download.log.join('\n'),
                          style: TextStyle(
                            color: AppTheme.subtext,
                            fontSize: 12,
                            fontFamily: 'monospace',
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            Divider(color: AppTheme.dark, height: 1),
            _SettingRow(
              label: 'Destination',
              value: download.sshConfig.target,
              trailing: IconButton(
                tooltip: 'Edit destination',
                icon: Icon(
                  Icons.edit_rounded,
                  size: 18,
                  color: AppTheme.subtext,
                ),
                onPressed: _editDestination,
              ),
            ),
            Divider(color: AppTheme.dark, height: 1),
            _SettingRow(
              label: 'Tools',
              value: kIsWeb
                  ? 'Not available in the web version'
                  : tools == null
                  ? 'yt-dlp not found next to the app'
                  : 'yt-dlp bundled, ffmpeg ${tools.hasFfmpeg ? 'bundled' : 'not found'}',
              valueColor: toolsReady ? AppTheme.white : Colors.orange,
            ),
          ],
        );
      },
    );
  }
}

class _ToggleSwitch extends StatelessWidget {
  final IconData icon;
  final String label;
  final String tooltip;
  final bool value;
  final ValueChanged<bool>? onChanged;

  const _ToggleSwitch({
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: AppTheme.subtext),
          const SizedBox(width: 6),
          Text(label, style: TextStyle(color: AppTheme.light, fontSize: 13)),
          Switch(
            value: value,
            activeTrackColor: AppTheme.green,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

class _SshConfigDialog extends StatefulWidget {
  final SshConfig initial;

  const _SshConfigDialog({required this.initial});

  @override
  State<_SshConfigDialog> createState() => _SshConfigDialogState();
}

class _SshConfigDialogState extends State<_SshConfigDialog> {
  late final TextEditingController _host;
  late final TextEditingController _port;
  late final TextEditingController _username;
  late final TextEditingController _password;
  late final TextEditingController _remoteDir;
  bool _obscurePassword = true;

  @override
  void initState() {
    super.initState();
    final c = widget.initial;
    _host = TextEditingController(text: c.host);
    _port = TextEditingController(text: c.port.toString());
    _username = TextEditingController(text: c.username);
    _password = TextEditingController(text: c.password);
    _remoteDir = TextEditingController(text: c.remoteDir);
  }

  @override
  void dispose() {
    _host.dispose();
    _port.dispose();
    _username.dispose();
    _password.dispose();
    _remoteDir.dispose();
    super.dispose();
  }

  void _submit() {
    final host = _host.text.trim();
    final port = int.tryParse(_port.text.trim());
    if (host.isEmpty || port == null || port < 1 || port > 65535) return;
    final remoteDir = _remoteDir.text.trim();
    Navigator.pop(
      context,
      widget.initial.copyWith(
        host: host,
        port: port,
        username: _username.text.trim(),
        password: _password.text,
        remoteDir: remoteDir.isEmpty ? SshConfig.defaults.remoteDir : remoteDir,
        clearKnownHostKey:
            host != widget.initial.host || port != widget.initial.port,
      ),
    );
  }

  void _forgetHostKey() {
    Navigator.pop(context, widget.initial.copyWith(clearKnownHostKey: true));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppTheme.card,
      title: Text(
        'Upload destination',
        style: TextStyle(color: AppTheme.white),
      ),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  final hostField = TextField(
                    controller: _host,
                    style: TextStyle(color: AppTheme.white),
                    decoration: InputDecoration(
                      labelText: 'Host',
                      prefixIcon: Icon(
                        Icons.dns_rounded,
                        color: AppTheme.subtext,
                      ),
                    ),
                  );
                  final portField = SizedBox(
                    width: 110,
                    child: TextField(
                      controller: _port,
                      style: TextStyle(color: AppTheme.white),
                      decoration: InputDecoration(labelText: 'Port'),
                      keyboardType: TextInputType.number,
                    ),
                  );
                  if (constraints.maxWidth < 380) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        hostField,
                        const SizedBox(height: 12),
                        portField,
                      ],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 3, child: hostField),
                      const SizedBox(width: 12),
                      portField,
                    ],
                  );
                },
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _username,
                style: TextStyle(color: AppTheme.white),
                decoration: InputDecoration(
                  labelText: 'SSH username',
                  prefixIcon: Icon(
                    Icons.person_rounded,
                    color: AppTheme.subtext,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _password,
                style: TextStyle(color: AppTheme.white),
                decoration: InputDecoration(
                  labelText: 'SSH password',
                  prefixIcon: Icon(Icons.lock_rounded, color: AppTheme.subtext),
                  suffixIcon: IconButton(
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility_off
                          : Icons.visibility,
                      color: AppTheme.subtext,
                    ),
                    onPressed: () =>
                        setState(() => _obscurePassword = !_obscurePassword),
                  ),
                ),
                obscureText: _obscurePassword,
                onSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _remoteDir,
                style: TextStyle(color: AppTheme.white),
                decoration: InputDecoration(
                  labelText: 'Remote directory',
                  prefixIcon: Icon(
                    Icons.folder_rounded,
                    color: AppTheme.subtext,
                  ),
                ),
                onSubmitted: (_) => _submit(),
              ),
            ],
          ),
        ),
      ),
      actions: [
        if (widget.initial.knownHostKey != null)
          TextButton(
            onPressed: _forgetHostKey,
            child: Text(
              'Forget host key',
              style: TextStyle(color: Colors.red.shade400),
            ),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text('Cancel', style: TextStyle(color: AppTheme.subtext)),
        ),
        ElevatedButton(onPressed: _submit, child: Text('Save')),
      ],
    );
  }
}
