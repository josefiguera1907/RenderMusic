import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../theme/app_theme.dart';
import '../providers/library_provider.dart';
import '../widgets/artist_card.dart';
import '../models/artist.dart';

class ArtistsScreen extends StatelessWidget {
  final void Function(Artist artist)? onArtistTap;

  const ArtistsScreen({super.key, this.onArtistTap});

  @override
  Widget build(BuildContext context) {
    return Consumer<LibraryProvider>(
      builder: (context, library, _) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
              child: Row(
                children: [
                  Text(
                    'Artists',
                    style: TextStyle(
                      color: AppTheme.white,
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    '${library.artists.length} artists',
                    style: TextStyle(color: AppTheme.subtext, fontSize: 14),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: library.artists.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.person_rounded,
                            color: AppTheme.subtext,
                            size: 64,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'No artists found',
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
                          final crossAxisCount = (constraints.maxWidth / 180)
                              .floor()
                              .clamp(3, 8);
                          return GridView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            gridDelegate:
                                SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: crossAxisCount,
                                  childAspectRatio: 0.95,
                                  crossAxisSpacing: 16,
                                  mainAxisSpacing: 16,
                                ),
                            itemCount: library.artists.length,
                            itemBuilder: (context, index) {
                              final artist = library.artists[index];
                              return ArtistCard(
                                artist: artist,
                                onTap: () => onArtistTap?.call(artist),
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
