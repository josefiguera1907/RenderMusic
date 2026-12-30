import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../theme/app_theme.dart';
import '../providers/library_provider.dart';
import '../widgets/album_card.dart';
import '../models/album.dart';

class AlbumsScreen extends StatelessWidget {
  final void Function(Album album)? onAlbumTap;

  const AlbumsScreen({super.key, this.onAlbumTap});

  @override
  Widget build(BuildContext context) {
    return Consumer<LibraryProvider>(
      builder: (context, library, _) {
        final allAlbums = [...library.recentAlbums, ...library.newestAlbums];
        // Deduplicate by id
        final seen = <String>{};
        final uniqueAlbums = allAlbums.where((a) => seen.add(a.id)).toList();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
              child: Row(
                children: [
                  Text(
                    'Albums',
                    style: TextStyle(
                      color: AppTheme.white,
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    '${uniqueAlbums.length} albums',
                    style: TextStyle(color: AppTheme.subtext, fontSize: 14),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: uniqueAlbums.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.album_rounded,
                            color: AppTheme.subtext,
                            size: 64,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'No albums found',
                            style: TextStyle(
                              color: AppTheme.white,
                              fontSize: 18,
                            ),
                          ),
                        ],
                      ),
                    )
                  : SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final crossAxisCount = (constraints.maxWidth / 200)
                              .floor()
                              .clamp(3, 6);
                          return GridView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            gridDelegate:
                                SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: crossAxisCount,
                                  childAspectRatio: 0.82,
                                  crossAxisSpacing: 16,
                                  mainAxisSpacing: 16,
                                ),
                            itemCount: uniqueAlbums.length,
                            itemBuilder: (context, index) {
                              final album = uniqueAlbums[index];
                              return AlbumCard(
                                album: album,
                                onTap: () => onAlbumTap?.call(album),
                              );
                            },
                          );
                        },
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }
}
