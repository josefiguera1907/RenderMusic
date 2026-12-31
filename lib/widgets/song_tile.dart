import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../theme/app_theme.dart';
import '../models/song.dart';
import '../providers/player_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/library_provider.dart';
import '../providers/jam_provider.dart';
import 'add_to_playlist_dialog.dart';

class SongTile extends StatelessWidget {
  final Song song;
  final int? index;
  final List<Song>? playlist;
  final bool showAlbum;
  final bool showArtist;
  final bool isPlaying;
  final String? playlistSourceId;
  final String? playlistSourceName;

  const SongTile({
    super.key,
    required this.song,
    this.index,
    this.playlist,
    this.showAlbum = false,
    this.showArtist = true,
    this.isPlaying = false,
    this.playlistSourceId,
    this.playlistSourceName,
  });

  @override
  Widget build(BuildContext context) {
    return Consumer2<PlayerProvider, AuthProvider>(
      builder: (context, player, auth, _) {
        final isCurrentPlaying = player.currentSong?.id == song.id;
        final jam = context.watch<JamProvider>();
        final coverUrl = song.coverArtId != null && auth.api != null
            ? auth.api!.getCoverArtUrl(song.coverArtId)
            : '';

        return Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () {
              if (jam.isGuest) {
                jam.addToQueue(song, play: true);
                return;
              }
              player.playSong(
                song,
                queue: playlist,
                index: index,
                sourcePlaylistId: playlistSourceId,
                sourcePlaylistName: playlistSourceName,
              );
            },
            hoverColor: AppTheme.hover,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: isCurrentPlaying
                    ? AppTheme.hover.withAlpha(128)
                    : Colors.transparent,
              ),
              child: Row(
                children: [
                  // Track number / playing indicator
                  SizedBox(
                    width: 32,
                    child: isCurrentPlaying
                        ? Icon(
                            Icons.equalizer_rounded,
                            color: AppTheme.green,
                            size: 18,
                          )
                        : index != null
                        ? Text(
                            '${index! + 1}',
                            style: TextStyle(
                              color: AppTheme.subtext,
                              fontSize: 14,
                            ),
                            textAlign: TextAlign.center,
                          )
                        : const SizedBox(),
                  ),

                  const SizedBox(width: 8),

                  // Cover art
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(4),
                      color: AppTheme.card,
                    ),
                    child: coverUrl.isNotEmpty
                        ? ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: Image.network(
                              coverUrl,
                              fit: BoxFit.cover,
                              errorBuilder: (a, b, c) => Icon(
                                Icons.music_note_rounded,
                                color: AppTheme.subtext,
                                size: 20,
                              ),
                            ),
                          )
                        : Icon(
                            Icons.music_note_rounded,
                            color: AppTheme.subtext,
                            size: 20,
                          ),
                  ),

                  const SizedBox(width: 12),

                  // Title & artist
                  Expanded(
                    flex: 4,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          song.title,
                          style: TextStyle(
                            color: isCurrentPlaying
                                ? AppTheme.green
                                : AppTheme.white,
                            fontSize: 14,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (showArtist)
                          Text(
                            song.artist,
                            style: TextStyle(
                              color: AppTheme.subtext,
                              fontSize: 12,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                      ],
                    ),
                  ),

                  if (showAlbum)
                    Expanded(
                      flex: 3,
                      child: Text(
                        song.album ?? '',
                        style: TextStyle(color: AppTheme.subtext, fontSize: 12),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),

                  const SizedBox(width: 12),

                  // Duration
                  if (!jam.isActive &&
                      MediaQuery.sizeOf(context).width >= 600) ...[
                    Text(
                      song.durationText,
                      style: TextStyle(color: AppTheme.subtext, fontSize: 12),
                    ),
                    const SizedBox(width: 8),
                  ],

                  if (jam.isActive)
                    IconButton(
                      icon: Icon(
                        Icons.playlist_add_rounded,
                        color: AppTheme.green,
                        size: 20,
                      ),
                      onPressed: () => jam.addToQueue(song),
                      tooltip: 'Add to Jam queue',
                    ),

                  // Add to a playlist
                  IconButton(
                    icon: Icon(
                      Icons.add_rounded,
                      color: AppTheme.subtext,
                      size: 18,
                    ),
                    onPressed: () => showAddToPlaylistDialog(context, song),
                    tooltip: 'Add to playlist',
                  ),
                  if (playlistSourceId != null)
                    IconButton(
                      icon: Icon(
                        Icons.remove_rounded,
                        color: AppTheme.subtext,
                        size: 18,
                      ),
                      onPressed: () => _removeFromPlaylist(context),
                      tooltip: 'Remove from playlist',
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _removeFromPlaylist(BuildContext context) async {
    final playlistId = playlistSourceId;
    if (playlistId == null) return;
    final library = context.read<LibraryProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final ok = await library.removeFromPlaylist(playlistId, song.id);
    if (!context.mounted) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Removed "${song.title}" from playlist'
              : 'Could not remove song',
        ),
        backgroundColor: ok ? AppTheme.greenDark : Colors.red.shade700,
      ),
    );
  }
}
