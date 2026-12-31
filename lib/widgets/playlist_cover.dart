import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/library_provider.dart';
import '../theme/app_theme.dart';

class PlaylistCover extends StatelessWidget {
  final String? playlistId;
  final String? coverArtId;
  final double size;
  final double borderRadius;
  final double iconSize;

  const PlaylistCover({
    super.key,
    required this.playlistId,
    required this.coverArtId,
    this.size = 40,
    this.borderRadius = 4,
    this.iconSize = 20,
  });

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryProvider>();
    final localPath = playlistId != null
        ? library.playlistCoverPath(playlistId!)
        : null;
    final url = library.coverArtUrl(coverArtId, size: size.round() * 2);
    final radius = BorderRadius.circular(borderRadius);

    Widget fallback() => Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: AppTheme.card, borderRadius: radius),
      child: Icon(
        Icons.queue_music_rounded,
        color: AppTheme.subtext,
        size: iconSize,
      ),
    );

    if (localPath != null && localPath.startsWith('data:')) {
      return ClipRRect(
        borderRadius: radius,
        child: Image.network(
          localPath,
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => fallback(),
        ),
      );
    }

    if (localPath != null) {
      return ClipRRect(
        borderRadius: radius,
        child: Image.file(
          File(localPath),
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => fallback(),
        ),
      );
    }

    if (url.isNotEmpty) {
      return ClipRRect(
        borderRadius: radius,
        child: Image.network(
          url,
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => fallback(),
        ),
      );
    }

    return fallback();
  }
}
