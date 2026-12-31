import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../theme/app_theme.dart';
import '../providers/library_provider.dart';
import '../models/song.dart';
import '../widgets/song_tile.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _controller = TextEditingController();
  List<Song> _results = [];
  bool _isSearching = false;
  Timer? _debounce;

  @override
  void dispose() {
    _controller.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  void _onSearch(String query) {
    _debounce?.cancel();
    if (query.trim().isEmpty) {
      setState(() {
        _results = [];
        _isSearching = false;
      });
      return;
    }

    _debounce = Timer(const Duration(milliseconds: 500), () async {
      setState(() => _isSearching = true);
      final library = context.read<LibraryProvider>();
      final results = await library.search(query.trim());
      if (mounted) {
        setState(() {
          _results = results;
          _isSearching = false;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Search bar
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
          child: TextField(
            controller: _controller,
            autofocus: true,
            style: TextStyle(color: AppTheme.white),
            decoration: InputDecoration(
              hintText: 'What do you want to listen to?',
              prefixIcon: Icon(Icons.search_rounded, color: AppTheme.subtext),
              suffixIcon: _controller.text.isNotEmpty
                  ? IconButton(
                      icon: Icon(Icons.close, color: AppTheme.subtext),
                      onPressed: () {
                        _controller.clear();
                        _onSearch('');
                      },
                    )
                  : null,
            ),
            onChanged: (value) {
              _onSearch(value);
              setState(() {});
            },
          ),
        ),

        // Results
        Expanded(
          child: _isSearching
              ? Center(child: CircularProgressIndicator(color: AppTheme.green))
              : _results.isEmpty
              ? Center(
                  child: _controller.text.isEmpty
                      ? Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.search_rounded,
                              color: AppTheme.subtext,
                              size: 64,
                            ),
                            const SizedBox(height: 16),
                            Text(
                              'Search for songs, artists, albums',
                              style: TextStyle(
                                color: AppTheme.subtext,
                                fontSize: 16,
                              ),
                            ),
                          ],
                        )
                      : Text(
                          'No results found',
                          style: TextStyle(
                            color: AppTheme.subtext,
                            fontSize: 16,
                          ),
                        ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: _results.length,
                  itemBuilder: (context, index) {
                    return SongTile(
                      song: _results[index],
                      index: index,
                      playlist: _results,
                      showAlbum: MediaQuery.sizeOf(context).width >= 600,
                      showArtist: true,
                    );
                  },
                ),
        ),
      ],
    );
  }
}
