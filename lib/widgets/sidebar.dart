import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../theme/app_theme.dart';
import '../providers/auth_provider.dart';

enum SidebarSection {
  home,
  library,
  albums,
  artists,
  playlists,
  search,
  settings,
}

class Sidebar extends StatelessWidget {
  final SidebarSection currentSection;
  final ValueChanged<SidebarSection> onSectionChanged;

  const Sidebar({
    super.key,
    required this.currentSection,
    required this.onSectionChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 240,
      color: AppTheme.black,
      child: Column(
        children: [
          // Logo
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
            child: Row(
              children: [
                Icon(Icons.music_note_rounded, color: AppTheme.green, size: 32),
                const SizedBox(width: 10),
                Text(
                  'RenderMusic',
                  style: TextStyle(
                    color: AppTheme.white,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),

          // Navigation items
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Column(
                children: [
                  _NavItem(
                    icon: Icons.home_rounded,
                    label: 'Home',
                    isSelected: currentSection == SidebarSection.home,
                    onTap: () => onSectionChanged(SidebarSection.home),
                  ),
                  _NavItem(
                    icon: Icons.search_rounded,
                    label: 'Search',
                    isSelected: currentSection == SidebarSection.search,
                    onTap: () => onSectionChanged(SidebarSection.search),
                  ),
                  _NavItem(
                    icon: Icons.library_music_rounded,
                    label: 'Your Library',
                    isSelected: currentSection == SidebarSection.library,
                    onTap: () => onSectionChanged(SidebarSection.library),
                  ),
                  const SizedBox(height: 16),
                  _NavItem(
                    icon: Icons.album_rounded,
                    label: 'Albums',
                    isSelected: currentSection == SidebarSection.albums,
                    onTap: () => onSectionChanged(SidebarSection.albums),
                  ),
                  _NavItem(
                    icon: Icons.person_rounded,
                    label: 'Artists',
                    isSelected: currentSection == SidebarSection.artists,
                    onTap: () => onSectionChanged(SidebarSection.artists),
                  ),
                  _NavItem(
                    icon: Icons.queue_music_rounded,
                    label: 'Playlists',
                    isSelected: currentSection == SidebarSection.playlists,
                    onTap: () => onSectionChanged(SidebarSection.playlists),
                  ),
                  const Spacer(),
                  _NavItem(
                    icon: Icons.settings_rounded,
                    label: 'Settings',
                    isSelected: currentSection == SidebarSection.settings,
                    onTap: () => onSectionChanged(SidebarSection.settings),
                  ),
                ],
              ),
            ),
          ),

          // Server info
          Container(
            padding: const EdgeInsets.all(16),
            child: Consumer<AuthProvider>(
              builder: (context, auth, _) {
                return Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: auth.isConnected ? AppTheme.green : Colors.red,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        auth.config?.url ?? 'Not connected',
                        style: TextStyle(color: AppTheme.subtext, fontSize: 12),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  const _NavItem({
    required this.icon,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(6),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(6),
          hoverColor: AppTheme.hover,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: isSelected ? AppTheme.hover : Colors.transparent,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              children: [
                Icon(
                  icon,
                  size: 22,
                  color: isSelected ? AppTheme.white : AppTheme.subtext,
                ),
                const SizedBox(width: 14),
                Text(
                  label,
                  style: TextStyle(
                    color: isSelected ? AppTheme.white : AppTheme.subtext,
                    fontSize: 14,
                    fontWeight: isSelected
                        ? FontWeight.w600
                        : FontWeight.normal,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
