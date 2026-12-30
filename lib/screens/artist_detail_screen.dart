import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../theme/app_theme.dart';
import '../providers/library_provider.dart';
import '../providers/player_provider.dart';
import '../providers/auth_provider.dart';
import '../models/artist.dart';
import '../models/song.dart';
import '../widgets/song_tile.dart';

class ArtistDetailScreen extends StatefulWidget {
  final Artist artist;
  final VoidCallback onClose;

  const ArtistDetailScreen({
    super.key,
    required this.artist,
    required this.onClose,
  });

  @override
  State<ArtistDetailScreen> createState() => _ArtistDetailScreenState();
}

class _ArtistDetailScreenState extends State<ArtistDetailScreen> {
  List<Song> _songs = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadSongs();
  }

  Future<void> _loadSongs() async {
    final songs = await context.read<LibraryProvider>().getArtistSongs(
      widget.artist.id,
    );
    if (mounted) {
      setState(() {
        _songs = songs;
        _loading = false;
      });
    }
  }

  List<(String, List<Song>)> _groupByAlbum() {
    if (_songs.isEmpty) return [];
    final groups = <String, List<Song>>{};
    final order = <String>[];
    for (final song in _songs) {
      final key = song.albumId ?? song.album ?? '';
      if (!groups.containsKey(key)) {
        groups[key] = [];
        order.add(key);
      }
      groups[key]!.add(song);
    }
    return [
      for (final key in order)
        (groups[key]!.first.album ?? 'Unknown Album', groups[key]!),
    ];
  }

  void _playAll() {
    if (_songs.isEmpty) return;
    context.read<PlayerProvider>().playSong(
      _songs.first,
      queue: _songs,
      index: 0,
    );
  }

  void _playShuffled() {
    if (_songs.isEmpty) return;
    final shuffled = List<Song>.from(_songs)..shuffle();
    context.read<PlayerProvider>().playSong(
      shuffled.first,
      queue: shuffled,
      index: 0,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 0, 0),
          child: IconButton(
            icon: Icon(Icons.arrow_back_rounded, color: AppTheme.white),
            tooltip: 'Back',
            onPressed: widget.onClose,
          ),
        ),
        Expanded(
          child: _loading
              ? Center(child: CircularProgressIndicator(color: AppTheme.green))
              : _buildContent(context),
        ),
      ],
    );
  }

  Widget _buildContent(BuildContext context) {
    if (_songs.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.person_off_rounded, color: AppTheme.subtext, size: 64),
            const SizedBox(height: 16),
            Text(
              'No songs found',
              style: TextStyle(color: AppTheme.white, fontSize: 18),
            ),
            const SizedBox(height: 8),
            Text(
              'No songs available for this artist',
              style: TextStyle(color: AppTheme.subtext, fontSize: 13),
            ),
          ],
        ),
      );
    }

    final groups = _groupByAlbum();

    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      children: [
        _buildHeader(context, groups.length),
        const SizedBox(height: 24),
        _buildTableHeader(),
        Divider(color: AppTheme.card, height: 1),
        for (final (albumName, songs) in groups) ...[
          Padding(
            padding: const EdgeInsets.only(top: 20, bottom: 8),
            child: Text(
              albumName,
              style: TextStyle(
                color: AppTheme.light,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          for (var i = 0; i < songs.length; i++)
            SongTile(
              song: songs[i],
              index: i,
              playlist: songs,
              showAlbum: false,
              showArtist: false,
            ),
        ],
      ],
    );
  }

  Widget _buildHeader(BuildContext context, int albumCount) {
    final auth = context.read<AuthProvider>();
    final coverUrl = widget.artist.coverArtId != null && auth.api != null
        ? auth.api!.getCoverArtUrl(widget.artist.coverArtId, size: 500)
        : '';

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 200,
          height: 200,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppTheme.card,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withAlpha(96),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: coverUrl.isNotEmpty
              ? ClipOval(
                  child: Image.network(
                    coverUrl,
                    fit: BoxFit.cover,
                    errorBuilder: (a, b, c) => _avatarFallback(),
                  ),
                )
              : _avatarFallback(),
        ),
        const SizedBox(width: 24),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'ARTIST',
                style: TextStyle(
                  color: AppTheme.subtext,
                  fontSize: 11,
                  letterSpacing: 1.5,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                widget.artist.name,
                style: TextStyle(
                  color: AppTheme.white,
                  fontSize: 34,
                  fontWeight: FontWeight.bold,
                  height: 1.1,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '$albumCount ${albumCount == 1 ? 'album' : 'albums'} • ${_songs.length} ${_songs.length == 1 ? 'song' : 'songs'}',
                style: TextStyle(color: AppTheme.light, fontSize: 14),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  ElevatedButton.icon(
                    onPressed: _playAll,
                    icon: const Icon(Icons.play_arrow_rounded, size: 22),
                    label: const Text('Play'),
                  ),
                  const SizedBox(width: 12),
                  OutlinedButton.icon(
                    onPressed: _playShuffled,
                    icon: const Icon(Icons.shuffle_rounded, size: 18),
                    label: const Text('Shuffle'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _avatarFallback() {
    return Center(
      child: Icon(Icons.person_rounded, color: AppTheme.subtext, size: 64),
    );
  }

  Widget _buildTableHeader() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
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
          const SizedBox(width: 48),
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
      ),
    );
  }
}
