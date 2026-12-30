import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../theme/app_theme.dart';
import '../providers/library_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/player_provider.dart';
import '../models/playlist.dart';
import '../models/song.dart';
import '../widgets/song_tile.dart';
import '../widgets/playlist_cover.dart';
import '../widgets/new_playlist_dialog.dart';

class PlaylistsScreen extends StatefulWidget {
  const PlaylistsScreen({super.key});

  @override
  State<PlaylistsScreen> createState() => _PlaylistsScreenState();
}

class _PlaylistsScreenState extends State<PlaylistsScreen> {
  Playlist? _selectedPlaylist;
  List<Song> _playlistSongs = [];
  bool _loadingSongs = false;
  double _listWidth = 280;
  bool _showSearchBar = false;
  final List<_PlaylistFilter> _filters = [
    const _PlaylistFilter(kind: _PlaylistFilterKind.own, value: ''),
  ];
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  KeyEventCallback? _keyHandler;

  @override
  void initState() {
    super.initState();
    _keyHandler = (KeyEvent event) {
      if (event is KeyDownEvent &&
          event.logicalKey == LogicalKeyboardKey.escape) {
        if (_searchFocusNode.hasFocus) return false;
        if (_selectedPlaylist != null) {
          setState(() {
            _selectedPlaylist = null;
            _playlistSongs = [];
            _loadingSongs = false;
          });
          return true;
        }
      }
      return false;
    };
    HardwareKeyboard.instance.addHandler(_keyHandler!);
  }

  @override
  void dispose() {
    final handler = _keyHandler;
    if (handler != null) {
      HardwareKeyboard.instance.removeHandler(handler);
    }
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<LibraryProvider>(
      builder: (context, library, _) {
        final auth = context.watch<AuthProvider>();
        final selected = _selectedPlaylist;
        final displayedSongs = selected != null
            ? (library.getCachedPlaylistSongs(selected.id) ?? _playlistSongs)
            : _playlistSongs;
        return Row(
          children: [
            // Playlists list
            Container(
              width: _listWidth,
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        'Playlists',
                        style: TextStyle(
                          color: AppTheme.white,
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        icon: Icon(
                          Icons.search_rounded,
                          color: (_showSearchBar || _filters.isNotEmpty)
                              ? AppTheme.green
                              : AppTheme.white,
                        ),
                        tooltip: 'Search playlists',
                        onPressed: () {
                          setState(() => _showSearchBar = !_showSearchBar);
                        },
                      ),
                      const SizedBox(width: 4),
                      IconButton(
                        icon: Icon(Icons.add_rounded, color: AppTheme.white),
                        tooltip: 'New playlist',
                        onPressed: _createPlaylist,
                      ),
                    ],
                  ),
                  if (_showSearchBar) ...[
                    const SizedBox(height: 10),
                    _buildSearchBar(auth.config?.username),
                  ],
                  const SizedBox(height: 8),
                  Expanded(
                    child: (() {
                      final playlists = _filterPlaylists(
                        library.playlists,
                        auth.config?.username,
                      );
                      if (playlists.isEmpty) {
                        return Center(
                          child: Text(
                            library.playlists.isEmpty
                                ? 'No playlists'
                                : 'No playlists match',
                            style: TextStyle(color: AppTheme.subtext),
                          ),
                        );
                      }
                      return ListView.builder(
                        itemCount: playlists.length,
                        itemBuilder: (context, index) {
                          final playlist = playlists[index];
                          final isSelected =
                              _selectedPlaylist?.id == playlist.id;
                          return ListTile(
                            selected: isSelected,
                            selectedTileColor: AppTheme.hover,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(6),
                            ),
                            leading: PlaylistCover(
                              playlistId: playlist.id,
                              coverArtId: playlist.coverArtId,
                              size: 40,
                            ),
                            title: Text(
                              playlist.name,
                              style: TextStyle(
                                color: AppTheme.white,
                                fontSize: 14,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              '${playlist.songCount ?? 0} songs',
                              style: TextStyle(
                                color: AppTheme.subtext,
                                fontSize: 12,
                              ),
                            ),
                            trailing: _canManage(auth, playlist)
                                ? IconButton(
                                    icon: Icon(
                                      Icons.edit_rounded,
                                      color: AppTheme.subtext,
                                      size: 18,
                                    ),
                                    tooltip: 'Edit playlist',
                                    onPressed: () =>
                                        _editPlaylist(library, playlist),
                                  )
                                : null,
                            onTap: () => _selectPlaylist(library, playlist),
                          );
                        },
                      );
                    }()),
                  ),
                ],
              ),
            ),

            // Resizable divider
            _ResizeHandle(
              onDrag: (delta) {
                setState(() {
                  _listWidth = (_listWidth + delta).clamp(240.0, 520.0);
                });
              },
            ),

            // Songs in selected playlist
            Expanded(
              child: _selectedPlaylist == null
                  ? Center(
                      child: Text(
                        'Select a playlist',
                        style: TextStyle(color: AppTheme.subtext, fontSize: 16),
                      ),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      _selectedPlaylist!.name,
                                      style: TextStyle(
                                        color: AppTheme.white,
                                        fontSize: 22,
                                        fontWeight: FontWeight.bold,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  _VisibilityBadge(
                                    isPublic:
                                        _selectedPlaylist!.isPublic ?? true,
                                  ),
                                  if (_selectedPlaylist!.owner != null &&
                                      _selectedPlaylist!.owner!.isNotEmpty) ...[
                                    const SizedBox(width: 8),
                                    _OwnerBadge(
                                      owner: _selectedPlaylist!.owner!,
                                    ),
                                  ],
                                ],
                              ),
                              if (_selectedPlaylist!.comment != null)
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Text(
                                    _selectedPlaylist!.comment!,
                                    style: TextStyle(
                                      color: AppTheme.subtext,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              const SizedBox(height: 16),
                              Center(
                                child: PlaylistCover(
                                  playlistId: _selectedPlaylist!.id,
                                  coverArtId: _selectedPlaylist!.coverArtId,
                                  size: 140,
                                  borderRadius: 8,
                                  iconSize: 44,
                                ),
                              ),
                              const SizedBox(height: 16),
                              Row(
                                children: [
                                  ElevatedButton.icon(
                                    onPressed: displayedSongs.isNotEmpty
                                        ? () {
                                            context
                                                .read<PlayerProvider>()
                                                .playSong(
                                                  displayedSongs.first,
                                                  queue: displayedSongs,
                                                  index: 0,
                                                  sourcePlaylistId:
                                                      _selectedPlaylist?.id,
                                                  sourcePlaylistName:
                                                      _selectedPlaylist?.name,
                                                );
                                          }
                                        : null,
                                    icon: Icon(
                                      Icons.play_arrow_rounded,
                                      size: 20,
                                    ),
                                    label: Text('Play'),
                                  ),
                                  const SizedBox(width: 12),
                                  Text(
                                    '${displayedSongs.length} songs',
                                    style: TextStyle(
                                      color: AppTheme.subtext,
                                      fontSize: 13,
                                    ),
                                  ),
                                  const Spacer(),
                                  if (_canManage(auth, _selectedPlaylist!)) ...[
                                    OutlinedButton.icon(
                                      onPressed: () => _editPlaylist(
                                        library,
                                        _selectedPlaylist!,
                                      ),
                                      icon: Icon(Icons.edit_rounded, size: 18),
                                      label: Text('Edit'),
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: AppTheme.light,
                                        side: BorderSide(color: AppTheme.hover),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    OutlinedButton.icon(
                                      onPressed: () =>
                                          _confirmDelete(_selectedPlaylist!),
                                      icon: Icon(
                                        Icons.delete_outline_rounded,
                                        size: 18,
                                      ),
                                      label: Text('Delete'),
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: Colors.red,
                                        side: BorderSide(color: Colors.red),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ),
                        ),
                        Divider(color: AppTheme.card, height: 1),
                        Expanded(
                          child: _loadingSongs
                              ? Center(
                                  child: CircularProgressIndicator(
                                    color: AppTheme.green,
                                  ),
                                )
                              : ListView.builder(
                                  itemCount: displayedSongs.length,
                                  itemBuilder: (context, index) {
                                    return SongTile(
                                      song: displayedSongs[index],
                                      index: index,
                                      playlist: displayedSongs,
                                      showAlbum: true,
                                      playlistSourceId: _selectedPlaylist?.id,
                                      playlistSourceName:
                                          _selectedPlaylist?.name,
                                    );
                                  },
                                ),
                        ),
                      ],
                    ),
            ),
          ],
        );
      },
    );
  }

  bool _canManage(AuthProvider auth, Playlist playlist) {
    if (auth.isAdmin) return true;
    final username = auth.config?.username;
    final owner = playlist.owner;
    return owner == null || owner.isEmpty || owner == username;
  }

  List<Playlist> _filterPlaylists(List<Playlist> all, String? username) {
    if (_filters.isEmpty) return all;
    return all.where((p) {
      return _filters.every((f) {
        switch (f.kind) {
          case _PlaylistFilterKind.own:
            final owner = p.owner;
            return owner == null || owner.isEmpty || owner == username;
          case _PlaylistFilterKind.text:
            final q = f.value.toLowerCase();
            return p.name.toLowerCase().contains(q) ||
                (p.owner?.toLowerCase().contains(q) ?? false);
        }
      });
    }).toList();
  }

  void _addFilter(String value) {
    final trimmed = value.trim();
    if (trimmed.isNotEmpty &&
        !_filters.any(
          (f) => f.kind == _PlaylistFilterKind.text && f.value == trimmed,
        )) {
      setState(() {
        _filters.add(
          _PlaylistFilter(kind: _PlaylistFilterKind.text, value: trimmed),
        );
      });
    }
    _searchController.clear();
    _searchFocusNode.requestFocus();
  }

  void _removeFilter(_PlaylistFilter filter) {
    setState(() => _filters.remove(filter));
  }

  void _addOwnFilter() {
    if (_filters.any((f) => f.kind == _PlaylistFilterKind.own)) return;
    setState(() {
      _filters.insert(
        0,
        const _PlaylistFilter(kind: _PlaylistFilterKind.own, value: ''),
      );
    });
  }

  Widget _buildSearchBar(String? username) {
    final hasOwn = _filters.any((f) => f.kind == _PlaylistFilterKind.own);
    final inputWidth = (_listWidth - 120).clamp(130.0, 240.0);
    return Container(
      clipBehavior: Clip.antiAlias,
      padding: const EdgeInsets.fromLTRB(8, 6, 2, 8),
      decoration: BoxDecoration(
        color: AppTheme.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.hover),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 2, right: 4),
            child: Icon(
              Icons.search_rounded,
              color: AppTheme.subtext,
              size: 16,
            ),
          ),
          if (!hasOwn)
            IconButton(
              icon: Icon(
                Icons.person_add_rounded,
                color: AppTheme.white,
                size: 16,
              ),
              tooltip: 'Filter my playlists',
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
              onPressed: _addOwnFilter,
            ),
          Expanded(
            child: Wrap(
              spacing: 6,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final filter in _filters)
                  _buildFilterChip(filter, username),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final maxWidth = constraints.hasBoundedWidth
                        ? constraints.maxWidth
                        : inputWidth;
                    final chipWidth = maxWidth.clamp(120.0, inputWidth);
                    final fieldWidth = (chipWidth - 20 - 14 - 4).clamp(
                      40.0,
                      400.0,
                    );
                    return SizedBox(
                      height: 28,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        decoration: BoxDecoration(
                          color: AppTheme.hover,
                          borderRadius: BorderRadius.circular(500),
                          border: Border.all(color: AppTheme.dark),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.add_rounded,
                              color: AppTheme.subtext,
                              size: 14,
                            ),
                            const SizedBox(width: 4),
                            SizedBox(
                              width: fieldWidth,
                              child: TextField(
                                controller: _searchController,
                                focusNode: _searchFocusNode,
                                style: TextStyle(
                                  color: AppTheme.white,
                                  fontSize: 12,
                                ),
                                decoration: InputDecoration(
                                  isDense: true,
                                  hintText: 'Add filter...',
                                  hintStyle: TextStyle(
                                    color: AppTheme.subtext,
                                    fontSize: 12,
                                  ),
                                  border: InputBorder.none,
                                  contentPadding: EdgeInsets.zero,
                                ),
                                onSubmitted: _addFilter,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          IconButton(
            icon: Icon(Icons.close_rounded, color: AppTheme.subtext, size: 16),
            tooltip: 'Close search',
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            onPressed: () {
              setState(() {
                _showSearchBar = false;
                _searchController.clear();
              });
            },
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(_PlaylistFilter filter, String? username) {
    final isOwn = filter.kind == _PlaylistFilterKind.own;
    final label = isOwn ? (username ?? 'Mías') : filter.value;
    return Container(
      padding: const EdgeInsets.only(left: 8, right: 4),
      decoration: BoxDecoration(
        color: AppTheme.hover,
        borderRadius: BorderRadius.circular(500),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isOwn) ...[
            Icon(Icons.person_rounded, color: AppTheme.white, size: 12),
            const SizedBox(width: 4),
          ],
          Text(label, style: TextStyle(color: AppTheme.white, fontSize: 12)),
          const SizedBox(width: 2),
          InkWell(
            onTap: () => _removeFilter(filter),
            borderRadius: BorderRadius.circular(500),
            child: Padding(
              padding: const EdgeInsets.all(2),
              child: Icon(
                Icons.close_rounded,
                color: AppTheme.subtext,
                size: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _selectPlaylist(LibraryProvider library, Playlist playlist) async {
    setState(() {
      _selectedPlaylist = playlist;
      _loadingSongs = true;
    });
    final songs = await library.getPlaylistSongs(playlist.id);
    setState(() {
      _playlistSongs = songs;
      _loadingSongs = false;
    });
  }

  Future<void> _createPlaylist() async {
    final messenger = ScaffoldMessenger.of(context);
    final result = await showDialog<PlaylistFormResult>(
      context: context,
      builder: (dialogContext) => const PlaylistFormDialog(),
    );
    if (result == null || result.name.isEmpty || !mounted) return;
    final ok = await context.read<LibraryProvider>().createPlaylistWithCover(
      result.name,
      coverBytes: result.coverBytes,
      isPublic: result.isPublic,
    );
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Playlist "${result.name}" created'
              : 'Could not create playlist',
        ),
        backgroundColor: ok ? AppTheme.greenDark : Colors.red.shade700,
      ),
    );
  }

  Future<void> _editPlaylist(LibraryProvider library, Playlist playlist) async {
    final messenger = ScaffoldMessenger.of(context);
    final result = await showDialog<PlaylistFormResult>(
      context: context,
      builder: (dialogContext) => PlaylistFormDialog(
        isEdit: true,
        initialName: playlist.name,
        initialCoverPath: library.playlistCoverPath(playlist.id),
        initialIsPublic: playlist.isPublic ?? true,
      ),
    );
    if (result == null || !mounted) return;

    var ok = true;
    if (result.coverBytes != null) {
      await library.setPlaylistCover(playlist.id, result.coverBytes!);
    } else if (result.removeCover) {
      await library.removePlaylistCover(playlist.id);
    }
    if (result.name != playlist.name) {
      ok = await library.renamePlaylist(playlist.id, result.name);
      if (ok && _selectedPlaylist?.id == playlist.id) {
        setState(() {
          _selectedPlaylist = playlist.copyWith(name: result.name);
        });
      }
    }
    final currentPublic = playlist.isPublic ?? true;
    if (result.isPublic != currentPublic) {
      final visOk = await library.updatePlaylistPublic(
        playlist.id,
        result.isPublic,
      );
      if (!visOk) ok = false;
      if (visOk && _selectedPlaylist?.id == playlist.id) {
        setState(() {
          _selectedPlaylist = playlist.copyWith(isPublic: result.isPublic);
        });
      }
    }
    messenger.showSnackBar(
      SnackBar(
        content: Text(ok ? 'Playlist updated' : 'Could not update playlist'),
        backgroundColor: ok ? AppTheme.greenDark : Colors.red.shade700,
      ),
    );
  }

  void _confirmDelete(Playlist playlist) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppTheme.card,
        title: Text('Delete playlist', style: TextStyle(color: AppTheme.white)),
        content: Text(
          'Are you sure you want to delete "${playlist.name}"?',
          style: TextStyle(color: AppTheme.light),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              _deletePlaylist(playlist);
            },
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  Future<void> _deletePlaylist(Playlist playlist) async {
    final messenger = ScaffoldMessenger.of(context);
    final ok = await context.read<LibraryProvider>().deletePlaylist(
      playlist.id,
    );
    if (!mounted) return;
    if (_selectedPlaylist?.id == playlist.id) {
      setState(() {
        _selectedPlaylist = null;
        _playlistSongs = [];
      });
    }
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Playlist "${playlist.name}" deleted'
              : 'Could not delete playlist',
        ),
        backgroundColor: ok ? AppTheme.greenDark : Colors.red.shade700,
      ),
    );
  }
}

enum _PlaylistFilterKind { own, text }

class _PlaylistFilter {
  final _PlaylistFilterKind kind;
  final String value;

  const _PlaylistFilter({required this.kind, required this.value});
}

class _ResizeHandle extends StatelessWidget {
  final void Function(double delta) onDrag;

  const _ResizeHandle({required this.onDrag});

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.resizeLeftRight,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragUpdate: (details) => onDrag(details.delta.dx),
        child: Container(
          width: 10,
          color: Colors.transparent,
          alignment: Alignment.center,
          child: Container(
            width: 2,
            height: double.infinity,
            color: AppTheme.card,
          ),
        ),
      ),
    );
  }
}

class _OwnerBadge extends StatelessWidget {
  final String owner;
  const _OwnerBadge({required this.owner});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AppTheme.hover,
        borderRadius: BorderRadius.circular(500),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.person_rounded, color: AppTheme.white, size: 12),
          const SizedBox(width: 4),
          Text(
            owner,
            style: TextStyle(
              color: AppTheme.white,
              fontSize: 11,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _VisibilityBadge extends StatelessWidget {
  final bool isPublic;
  const _VisibilityBadge({required this.isPublic});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: isPublic ? AppTheme.greenDark : AppTheme.hover,
        borderRadius: BorderRadius.circular(500),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isPublic ? Icons.public_rounded : Icons.lock_rounded,
            color: AppTheme.white,
            size: 12,
          ),
          const SizedBox(width: 4),
          Text(
            isPublic ? 'Public' : 'Private',
            style: TextStyle(
              color: AppTheme.white,
              fontSize: 11,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
