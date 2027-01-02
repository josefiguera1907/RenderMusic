import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'theme/app_theme.dart';
import 'providers/auth_provider.dart';
import 'providers/player_provider.dart';
import 'providers/library_provider.dart';
import 'providers/jam_provider.dart';
import 'screens/login_screen.dart';
import 'screens/home_screen.dart';
import 'screens/library_screen.dart';
import 'screens/albums_screen.dart';
import 'screens/artists_screen.dart';
import 'screens/playlists_screen.dart';
import 'screens/search_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/album_detail_screen.dart';
import 'screens/artist_detail_screen.dart';
import 'models/album.dart';
import 'models/artist.dart';
import 'widgets/sidebar.dart';
import 'widgets/player_bar.dart';

void _configureServices(BuildContext context, AuthProvider auth) {
  final salt = DateTime.now().millisecondsSinceEpoch.toRadixString(16);
  final token = md5
      .convert(utf8.encode(auth.config!.password + salt))
      .toString();
  final authParams =
      'u=${auth.config!.username}&t=$token&s=$salt&v=1.16.1&c=RenderMusic&f=json';
  context.read<PlayerProvider>().configurePlayer(
    baseUrl: auth.config!.url,
    authParams: authParams,
  );
  context.read<LibraryProvider>().setApi(auth.api);
  context.read<LibraryProvider>().loadPlaylistCovers();
  // After a page reload the Jam this browser was in is put back together.
  unawaited(
    context.read<JamProvider>().resume(
      context.read<PlayerProvider>(),
      userName: auth.config!.username,
      serverUrl: auth.config!.url,
    ),
  );
}

class RenderMusicApp extends StatefulWidget {
  const RenderMusicApp({super.key});

  @override
  State<RenderMusicApp> createState() => _RenderMusicAppState();
}

class _RenderMusicAppState extends State<RenderMusicApp> {
  bool _servicesConfigured = false;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'RenderMusic',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      home: Consumer<AuthProvider>(
        builder: (context, auth, _) {
          if (auth.isConnected) {
            if (!_servicesConfigured) {
              _servicesConfigured = true;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                _configureServices(context, auth);
              });
            }
            return const MainShell();
          } else {
            if (_servicesConfigured) {
              _servicesConfigured = false;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                context.read<LibraryProvider>().setApi(null);
                context.read<JamProvider>().leave();
              });
            }
          }
          return const LoginScreen();
        },
      ),
    );
  }
}

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  SidebarSection _currentSection = SidebarSection.home;
  Widget? _detail;

  Widget _buildScreen() {
    switch (_currentSection) {
      case SidebarSection.home:
        return HomeScreen(onAlbumTap: _openAlbum);
      case SidebarSection.library:
        return const LibraryScreen();
      case SidebarSection.albums:
        return AlbumsScreen(onAlbumTap: _openAlbum);
      case SidebarSection.artists:
        return ArtistsScreen(onArtistTap: _openArtist);
      case SidebarSection.playlists:
        return const PlaylistsScreen();
      case SidebarSection.search:
        return const SearchScreen();
      case SidebarSection.settings:
        return const SettingsScreen();
    }
  }

  void _openAlbum(Album album) {
    setState(() {
      _detail = AlbumDetailScreen(
        album: album,
        onClose: () => setState(() => _detail = null),
      );
    });
  }

  void _openArtist(Artist artist) {
    setState(() {
      _detail = ArtistDetailScreen(
        artist: artist,
        onClose: () => setState(() => _detail = null),
      );
    });
  }

  void _select(SidebarSection section) {
    setState(() {
      _currentSection = section;
      _detail = null;
    });
  }

  int get _mobileIndex => switch (_currentSection) {
    SidebarSection.home => 0,
    SidebarSection.search => 1,
    SidebarSection.library => 2,
    SidebarSection.playlists => 3,
    _ => 4,
  };

  void _showMore() {
    const sections = [
      (SidebarSection.albums, Icons.album_rounded, 'Albums'),
      (SidebarSection.artists, Icons.person_rounded, 'Artists'),
      (SidebarSection.settings, Icons.settings_rounded, 'Settings'),
    ];
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.card,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (section, icon, label) in sections)
              ListTile(
                leading: Icon(icon, color: AppTheme.white),
                title: Text(
                  label,
                  style: TextStyle(color: AppTheme.white, fontSize: 14),
                ),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _select(section);
                },
              ),
          ],
        ),
      ),
    );
  }

  void _mobileSelect(int index) {
    switch (index) {
      case 0:
        _select(SidebarSection.home);
      case 1:
        _select(SidebarSection.search);
      case 2:
        _select(SidebarSection.library);
      case 3:
        _select(SidebarSection.playlists);
      default:
        _showMore();
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final mobile = constraints.maxWidth < 720;
        final content = Stack(
          children: [
            Positioned.fill(child: _detail ?? _buildScreen()),
            if (!mobile)
              Positioned(top: 12, right: 16, child: _CurrentUserBadge()),
          ],
        );
        final scaffold = mobile
            ? Scaffold(
                backgroundColor: AppTheme.black,
                body: Column(
                  children: [
                    Expanded(child: SafeArea(bottom: false, child: content)),
                    const PlayerBar(),
                  ],
                ),
                bottomNavigationBar: Container(
                  color: AppTheme.dark,
                  child: NavigationBar(
                    backgroundColor: AppTheme.dark,
                    indicatorColor: AppTheme.green.withAlpha(50),
                    surfaceTintColor: Colors.transparent,
                    selectedIndex: _mobileIndex,
                    onDestinationSelected: _mobileSelect,
                    destinations: [
                      for (final (icon, selected, label) in [
                        (Icons.home_rounded, Icons.home_rounded, 'Home'),
                        (Icons.search_rounded, Icons.search_rounded, 'Search'),
                        (
                          Icons.library_music_outlined,
                          Icons.library_music_rounded,
                          'Library',
                        ),
                        (
                          Icons.queue_music_outlined,
                          Icons.queue_music_rounded,
                          'Playlists',
                        ),
                        (Icons.menu_rounded, Icons.menu_rounded, 'More'),
                      ])
                        NavigationDestination(
                          icon: Icon(icon, color: AppTheme.subtext),
                          selectedIcon: Icon(selected, color: AppTheme.green),
                          label: label,
                        ),
                    ],
                  ),
                ),
              )
            : Scaffold(
                body: Column(
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Sidebar(
                            currentSection: _currentSection,
                            onSectionChanged: _select,
                          ),
                          Expanded(child: content),
                        ],
                      ),
                    ),
                    const PlayerBar(),
                  ],
                ),
              );
        return PopScope(
          canPop: _detail == null,
          onPopInvokedWithResult: (didPop, result) {
            if (!didPop) setState(() => _detail = null);
          },
          child: scaffold,
        );
      },
    );
  }
}

class _CurrentUserBadge extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final username = auth.config?.username ?? '';
    final initial = username.isNotEmpty ? username[0].toUpperCase() : '?';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: AppTheme.dark,
        borderRadius: BorderRadius.circular(500),
        border: Border.all(color: AppTheme.hover),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(
            radius: 12,
            backgroundColor: AppTheme.green,
            child: Text(
              initial,
              style: const TextStyle(
                color: Colors.black,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            username,
            style: TextStyle(
              color: AppTheme.white,
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
