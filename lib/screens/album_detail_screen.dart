import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../theme/app_theme.dart';
import '../providers/library_provider.dart';
import '../providers/player_provider.dart';
import '../providers/auth_provider.dart';
import '../models/album.dart';
import '../models/song.dart';
import '../widgets/song_tile.dart';

class AlbumDetailScreen extends StatefulWidget {
  final Album album;
  final VoidCallback onClose;

  const AlbumDetailScreen({
    super.key,
    required this.album,
    required this.onClose,
  });

  @override
  State<AlbumDetailScreen> createState() => _AlbumDetailScreenState();
}

class _AlbumDetailScreenState extends State<AlbumDetailScreen> {
  List<Song> _songs = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadSongs();
  }

  Future<void> _loadSongs() async {
    final songs = await context.read<LibraryProvider>().getAlbumSongs(
      widget.album.id,
    );
    if (mounted) {
      setState(() {
        _songs = songs;
        _loading = false;
      });
    }
  }

  int get _totalSeconds => _songs.fold(0, (sum, s) => sum + (s.duration ?? 0));

  String _formatDuration(int seconds) {
    if (seconds <= 0) return '--:--';
    final h = seconds ~/ 3600;
    final m = (seconds % 3600) ~/ 60;
    final s = seconds % 60;
    if (h > 0) return '${h}h ${m.toString().padLeft(2, '0')}m';
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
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
            Icon(Icons.music_off_rounded, color: AppTheme.subtext, size: 64),
            const SizedBox(height: 16),
            Text(
              'No songs found',
              style: TextStyle(color: AppTheme.white, fontSize: 18),
            ),
            const SizedBox(height: 8),
            Text(
              'This album has no songs',
              style: TextStyle(color: AppTheme.subtext, fontSize: 13),
            ),
          ],
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      children: [
        _buildHeader(context),
        const SizedBox(height: 24),
        _buildTableHeader(),
        Divider(color: AppTheme.card, height: 1),
        ...List.generate(_songs.length, (index) {
          return SongTile(
            song: _songs[index],
            index: index,
            playlist: _songs,
            showArtist: true,
          );
        }),
      ],
    );
  }

  Widget _buildHeader(BuildContext context) {
    final auth = context.read<AuthProvider>();
    final coverUrl = widget.album.coverArtId != null && auth.api != null
        ? auth.api!.getCoverArtUrl(widget.album.coverArtId, size: 500)
        : '';

    final narrow = MediaQuery.sizeOf(context).width < 640;
    final cover = Container(
      width: 200,
      height: 200,
      decoration: BoxDecoration(
        color: AppTheme.card,
        borderRadius: BorderRadius.circular(8),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(96),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: coverUrl.isNotEmpty
          ? ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.network(
                coverUrl,
                fit: BoxFit.cover,
                errorBuilder: (a, b, c) => _coverFallback(),
              ),
            )
          : _coverFallback(),
    );
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'ALBUM',
          style: TextStyle(
            color: AppTheme.subtext,
            fontSize: 11,
            letterSpacing: 1.5,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          widget.album.name,
          style: TextStyle(
            color: AppTheme.white,
            fontSize: narrow ? 26 : 34,
            fontWeight: FontWeight.bold,
            height: 1.1,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          [
            widget.album.artist,
            widget.album.year?.toString(),
          ].whereType<String>().join(' • '),
          style: TextStyle(color: AppTheme.light, fontSize: 14),
        ),
        const SizedBox(height: 4),
        Text(
          '${_songs.length} songs, ${_formatDuration(_totalSeconds)}',
          style: TextStyle(color: AppTheme.subtext, fontSize: 13),
        ),
        const SizedBox(height: 20),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          children: [
            ElevatedButton.icon(
              onPressed: _playAll,
              icon: const Icon(Icons.play_arrow_rounded, size: 22),
              label: const Text('Play'),
            ),
            OutlinedButton.icon(
              onPressed: _playShuffled,
              icon: const Icon(Icons.shuffle_rounded, size: 18),
              label: const Text('Shuffle'),
            ),
          ],
        ),
      ],
    );
    if (narrow) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Center(child: cover),
          const SizedBox(height: 16),
          info,
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        cover,
        const SizedBox(width: 24),
        Expanded(child: info),
      ],
    );
  }

  Widget _coverFallback() {
    return Center(
      child: Icon(Icons.album_rounded, color: AppTheme.subtext, size: 64),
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
          if (MediaQuery.sizeOf(context).width >= 600) ...[
            Expanded(
              flex: 3,
              child: Text(
                'ARTIST',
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
    );
  }
}
