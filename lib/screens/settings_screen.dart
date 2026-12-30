import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../theme/app_theme.dart';
import '../providers/auth_provider.dart';
import '../providers/library_provider.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  static const String packageInfoVersion = '1.0.2';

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
              return Row(
                children: [
                  if (auth.isAdmin)
                    ElevatedButton.icon(
                      onPressed:
                          library.isScanning ? null : () => _refreshLibrary(context),
                      icon: Icon(Icons.refresh_rounded, size: 18),
                      label: Text(library.isScanning ? 'Scanning...' : 'Refresh Library'),
                    ),
                  if (auth.isAdmin) const SizedBox(width: 12),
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
          const SizedBox(height: 32),

          // About
          _Section(title: 'About'),
          const SizedBox(height: 12),
          _SettingsCard(
            children: [
              _SettingRow(label: 'App', value: 'RenderMusic Client'),
              Divider(color: AppTheme.card, height: 1),
              _SettingRow(
                label: 'Version',
                value: packageInfoVersion,
              ),
              Divider(color: AppTheme.card, height: 1),
              _SettingRow(label: 'Compatible with', value: 'Subsonic / Navidrome'),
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

  void _showDisconnectDialog(BuildContext context) {    showDialog(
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

  const _SettingRow({
    required this.label,
    required this.value,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(color: AppTheme.subtext, fontSize: 14)),
          Text(
            value,
            style: TextStyle(
              color: valueColor ?? AppTheme.white,
              fontSize: 14,
            ),
          ),
        ],
      ),
    );
  }
}
