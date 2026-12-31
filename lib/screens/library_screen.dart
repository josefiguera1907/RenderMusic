import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../theme/app_theme.dart';
import '../providers/library_provider.dart';
import '../widgets/song_tile.dart';

class LibraryScreen extends StatelessWidget {
  const LibraryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<LibraryProvider>(
      builder: (context, library, _) {
        return Column(
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
              child: Row(
                children: [
                  Text(
                    'Your Library',
                    style: TextStyle(
                      color: AppTheme.white,
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Content
            Expanded(
              child: _buildContent(
                library,
                narrow: MediaQuery.sizeOf(context).width < 600,
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildContent(LibraryProvider library, {required bool narrow}) {
    final songs = library.allSongs;

    if (songs.isEmpty) {
      if (library.allSongsLoading) {
        return Center(child: CircularProgressIndicator(color: AppTheme.white));
      }
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.library_music_rounded,
              color: AppTheme.subtext,
              size: 64,
            ),
            const SizedBox(height: 16),
            Text(
              'No songs found',
              style: TextStyle(color: AppTheme.white, fontSize: 18),
            ),
            const SizedBox(height: 8),
            Text(
              'Your library will appear here',
              style: TextStyle(color: AppTheme.subtext, fontSize: 13),
            ),
          ],
        ),
      );
    }

    return Column(
      children: [
        // Header row
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
          child: Row(
            children: [
              SizedBox(
                width: 40,
                child: Text(
                  '#',
                  style: TextStyle(color: AppTheme.subtext, fontSize: 12),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(width: 48),
              const SizedBox(width: 12),
              Expanded(
                flex: 4,
                child: Text(
                  'TITLE',
                  style: TextStyle(
                    color: AppTheme.subtext,
                    fontSize: 11,
                    letterSpacing: 1,
                  ),
                ),
              ),
              if (!narrow) ...[
                Expanded(
                  flex: 3,
                  child: Text(
                    'ALBUM',
                    style: TextStyle(
                      color: AppTheme.subtext,
                      fontSize: 11,
                      letterSpacing: 1,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  'TIME',
                  style: TextStyle(
                    color: AppTheme.subtext,
                    fontSize: 11,
                    letterSpacing: 1,
                  ),
                ),
                const SizedBox(width: 40),
              ],
            ],
          ),
        ),
        Divider(color: AppTheme.card, height: 1),
        Expanded(
          child: ListView.builder(
            itemCount: songs.length,
            itemBuilder: (context, index) {
              return SongTile(
                song: songs[index],
                index: index,
                playlist: songs,
                showAlbum: !narrow,
              );
            },
          ),
        ),
      ],
    );
  }
}
