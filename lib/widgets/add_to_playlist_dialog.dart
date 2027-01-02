import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../theme/app_theme.dart';
import '../models/song.dart';
import '../providers/library_provider.dart';
import 'new_playlist_dialog.dart';

Future<void> showAddToPlaylistDialog(BuildContext context, Song song) async {
  final library = context.read<LibraryProvider>();
  final messenger = ScaffoldMessenger.of(context);

  await showDialog<void>(
    context: context,
    builder: (dialogContext) {
      return AlertDialog(
        backgroundColor: AppTheme.card,
        title: Text('Add to playlist', style: TextStyle(color: AppTheme.white)),
        content: SizedBox(
          width: 360,
          height: 300,
          child: Consumer<LibraryProvider>(
            builder: (context, lib, _) {
              if (lib.playlists.isEmpty) {
                return Center(
                  child: Text(
                    'No playlists yet',
                    style: TextStyle(color: AppTheme.subtext, fontSize: 14),
                  ),
                );
              }
              return ListView.builder(
                shrinkWrap: true,
                itemCount: lib.playlists.length,
                itemBuilder: (context, index) {
                  final playlist = lib.playlists[index];
                  return ListTile(
                    leading: Icon(
                      Icons.queue_music_rounded,
                      color: AppTheme.green,
                      size: 20,
                    ),
                    title: Text(
                      playlist.name,
                      style: TextStyle(color: AppTheme.white, fontSize: 14),
                    ),
                    subtitle: Text(
                      '${playlist.songCount ?? 0} songs',
                      style: TextStyle(color: AppTheme.subtext, fontSize: 12),
                    ),
                    onTap: () async {
                      Navigator.pop(dialogContext);
                      final ok = await library.addToPlaylist(
                        playlist.id,
                        song.id,
                      );
                      messenger.showSnackBar(
                        SnackBar(
                          content: Text(
                            ok
                                ? 'Added "${song.title}" to "${playlist.name}"'
                                : 'Could not add song to playlist',
                          ),
                          backgroundColor: ok
                              ? AppTheme.greenDark
                              : Colors.red.shade700,
                        ),
                      );
                    },
                  );
                },
              );
            },
          ),
        ),
        actions: [
          TextButton.icon(
            icon: Icon(Icons.add_rounded, color: AppTheme.green),
            label: Text(
              'New playlist',
              style: TextStyle(color: AppTheme.green),
            ),
            onPressed: () {
              Navigator.pop(dialogContext);
              _promptAndCreatePlaylist(context, song, messenger);
            },
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
        ],
      );
    },
  );
}

Future<void> _promptAndCreatePlaylist(
  BuildContext context,
  Song song,
  ScaffoldMessengerState messenger,
) async {
  final library = context.read<LibraryProvider>();
  final result = await showDialog<PlaylistFormResult>(
    context: context,
    builder: (dialogContext) => const PlaylistFormDialog(),
  );
  final name = result?.name;
  if (name == null || name.isEmpty) return;
  final ok = await library.createPlaylistWithCover(
    name,
    songIds: [song.id],
    coverBytes: result!.coverBytes,
    isPublic: result.isPublic,
  );
  messenger.showSnackBar(
    SnackBar(
      content: Text(
        ok
            ? 'Playlist "$name" created with "${song.title}"'
            : 'Could not create playlist',
      ),
      backgroundColor: ok ? AppTheme.greenDark : Colors.red.shade700,
    ),
  );
}
