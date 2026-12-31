import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../theme/app_theme.dart';
import '../providers/library_provider.dart';
import '../providers/player_provider.dart';
import '../providers/auth_provider.dart';
import '../widgets/album_card.dart';
import '../widgets/song_tile.dart';
import '../models/album.dart';
import '../models/song.dart';

class HomeScreen extends StatelessWidget {
  final void Function(Album album)? onAlbumTap;

  const HomeScreen({super.key, this.onAlbumTap});

  @override
  Widget build(BuildContext context) {
    return Consumer<LibraryProvider>(
      builder: (context, library, _) {
        final hasData =
            library.randomSongs.isNotEmpty ||
            library.recentAlbums.isNotEmpty ||
            library.newestAlbums.isNotEmpty ||
            library.starredSongs.isNotEmpty;

        return Column(
          children: [
            // Error banner (non-blocking)
            if (library.error != null)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 10,
                ),
                color: Colors.orange.withAlpha(30),
                child: Row(
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      color: Colors.orange,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Some data could not be loaded. Check console for details.',
                        style: TextStyle(
                          color: Colors.orange.shade300,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () => library.refresh(),
                      child: Text(
                        'Retry',
                        style: TextStyle(color: Colors.orange),
                      ),
                    ),
                  ],
                ),
              ),

            // Loading bar
            if (library.isLoading)
              const LinearProgressIndicator(
                backgroundColor: Colors.transparent,
              ),

            // Content
            Expanded(
              child: hasData
                  ? _buildContent(context, library)
                  : library.isLoading
                  ? Center(
                      child: CircularProgressIndicator(color: AppTheme.green),
                    )
                  : _buildEmptyState(context, library),
            ),
          ],
        );
      },
    );
  }

  Widget _buildEmptyState(BuildContext context, LibraryProvider library) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.music_note_rounded, color: AppTheme.subtext, size: 64),
          const SizedBox(height: 16),
          Text(
            'Your library is empty',
            style: TextStyle(
              color: AppTheme.white,
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Add music to your Navidrome server to get started',
            style: TextStyle(color: AppTheme.subtext, fontSize: 14),
          ),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: () => library.refresh(),
            icon: Icon(Icons.refresh_rounded, size: 18),
            label: Text('Refresh'),
          ),
        ],
      ),
    );
  }

  Widget _buildContent(BuildContext context, LibraryProvider library) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _getGreeting(),
            style: TextStyle(
              color: AppTheme.white,
              fontSize: 28,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 24),

          // Quick Play - Random Songs
          if (library.randomSongs.isNotEmpty) ...[
            _SectionTitle(title: 'Quick Play'),
            const SizedBox(height: 8),
            SizedBox(
              height: 200,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: library.randomSongs.take(10).length,
                itemBuilder: (context, index) {
                  final song = library.randomSongs[index];
                  final auth = context.read<AuthProvider>();
                  final coverUrl = song.coverArtId != null && auth.api != null
                      ? auth.api!.getCoverArtUrl(song.coverArtId)
                      : '';
                  return _QuickPlayCard(
                    song: song,
                    coverUrl: coverUrl,
                    onTap: () {
                      context.read<PlayerProvider>().playSong(
                        song,
                        queue: library.randomSongs,
                        index: index,
                      );
                    },
                  );
                },
              ),
            ),
            const SizedBox(height: 32),
          ],

          // Recent Albums
          if (library.recentAlbums.isNotEmpty) ...[
            _SectionTitle(title: 'Recently Played'),
            const SizedBox(height: 8),
            _AlbumGrid(albums: library.recentAlbums, onAlbumTap: onAlbumTap),
            const SizedBox(height: 32),
          ],

          // New Albums
          if (library.newestAlbums.isNotEmpty) ...[
            _SectionTitle(title: 'Newest Albums'),
            const SizedBox(height: 8),
            _AlbumGrid(albums: library.newestAlbums, onAlbumTap: onAlbumTap),
            const SizedBox(height: 32),
          ],

          // Most Played
          if (library.mostPlayedAlbums.isNotEmpty) ...[
            _SectionTitle(title: 'Most Played'),
            const SizedBox(height: 8),
            _AlbumGrid(
              albums: library.mostPlayedAlbums,
              onAlbumTap: onAlbumTap,
            ),
            const SizedBox(height: 32),
          ],

          // Starred
          if (library.starredSongs.isNotEmpty) ...[
            _SectionTitle(title: 'Starred Songs'),
            const SizedBox(height: 8),
            ...List.generate(library.starredSongs.take(10).length, (index) {
              final song = library.starredSongs[index];
              return SongTile(
                song: song,
                index: index,
                playlist: library.starredSongs,
                showAlbum: MediaQuery.sizeOf(context).width >= 600,
              );
            }),
            const SizedBox(height: 32),
          ],
        ],
      ),
    );
  }

  String _getGreeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Buenos días';
    if (hour < 18) return 'Buenas tardes';
    return 'Buenas noches';
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;
  const _SectionTitle({required this.title});

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: TextStyle(
        color: AppTheme.white,
        fontSize: 22,
        fontWeight: FontWeight.bold,
      ),
    );
  }
}

class _AlbumGrid extends StatelessWidget {
  final List<Album> albums;
  final void Function(Album album)? onAlbumTap;
  const _AlbumGrid({required this.albums, this.onAlbumTap});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = (constraints.maxWidth / 200).floor().clamp(2, 6);
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            childAspectRatio: 0.82,
            crossAxisSpacing: 16,
            mainAxisSpacing: 16,
          ),
          itemCount: albums.length,
          itemBuilder: (context, index) {
            final album = albums[index];
            return AlbumCard(
              album: album,
              onTap: () => onAlbumTap?.call(album),
            );
          },
        );
      },
    );
  }
}

class _QuickPlayCard extends StatelessWidget {
  final Song song;
  final String coverUrl;
  final VoidCallback onTap;

  const _QuickPlayCard({
    required this.song,
    required this.coverUrl,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 12),
      child: Material(
        color: AppTheme.card,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          hoverColor: AppTheme.hover,
          child: Container(
            width: 150,
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 130,
                  height: 130,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(6),
                    color: AppTheme.hover,
                  ),
                  child: coverUrl.isNotEmpty
                      ? ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              Image.network(
                                coverUrl,
                                fit: BoxFit.cover,
                                errorBuilder: (a, b, c) => Icon(
                                  Icons.music_note_rounded,
                                  color: AppTheme.subtext,
                                  size: 40,
                                ),
                              ),
                              Positioned(
                                bottom: 4,
                                right: 4,
                                child: Container(
                                  width: 32,
                                  height: 32,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: AppTheme.green,
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withAlpha(128),
                                        blurRadius: 6,
                                      ),
                                    ],
                                  ),
                                  child: Icon(
                                    Icons.play_arrow_rounded,
                                    color: AppTheme.black,
                                    size: 20,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        )
                      : Center(
                          child: Icon(
                            Icons.music_note_rounded,
                            color: AppTheme.subtext,
                            size: 40,
                          ),
                        ),
                ),
                const SizedBox(height: 8),
                Text(
                  song.title,
                  style: TextStyle(
                    color: AppTheme.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  song.artist,
                  style: TextStyle(color: AppTheme.subtext, fontSize: 11),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
