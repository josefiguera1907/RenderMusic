import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'ytdl_service.dart';

class YtMusicException implements Exception {
  final String message;

  const YtMusicException(this.message);

  @override
  String toString() => message;
}

class YtMusicCatalogSong {
  final String id;
  final String track;
  final List<String> artists;
  final String album;
  final String? coverUrl;

  const YtMusicCatalogSong({
    required this.id,
    required this.track,
    required this.artists,
    required this.album,
    this.coverUrl,
  });
}

class YtMusicAlbum {
  final String id;
  final String name;
  final String? year;
  final String? coverUrl;

  const YtMusicAlbum({
    required this.id,
    required this.name,
    required this.year,
    required this.coverUrl,
  });
}

class YtMusicLookup {
  final String? title;
  final String? artist;
  final YtMusicCatalogSong? song;

  const YtMusicLookup({this.title, this.artist, this.song});

  static const YtMusicLookup empty = YtMusicLookup();

  bool get isEmpty => title == null && song == null;
}

class YtMusicSearchSong {
  final String id;
  final String title;
  final String artist;
  final int? seconds;

  const YtMusicSearchSong(this.id, this.title, this.artist, {this.seconds});
}

class YtMusicPage {
  final Map<String, String> tags;
  final String key;
  final String version;
  final Map<String, String> headers;

  const YtMusicPage({
    required this.tags,
    required this.key,
    required this.version,
    required this.headers,
  });

  String? get title => tags['title'];
  String? get description => tags['description'];
  String? get artist =>
      YtMusicService.looksLikeArtist(description) ? description : null;
}

class YtMusicService {
  YtMusicService({http.Client? client, YtdlService? ytdl})
    : _client = client ?? http.Client(),
      _ytdl = ytdl ?? YtdlService();

  final http.Client _client;
  final YtdlService _ytdl;

  static const String _userAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';
  static const String _defaultApiKey =
      'AIzaSyC9XL3ZjWddXya6X74dJoCTL-WEYFDNX30';
  static const String _defaultClientVersion = '1.20261213.16.00';
  static const Duration _timeout = Duration(seconds: 20);
  static const int minMatchScore = 5;
  static const int _maxCandidates = 6;
  static const String _coverSize = 'w1200-h1200-p';

  static final RegExp _videoId = RegExp(
    r'(?:youtu\.be/|/shorts/|/live/|/embed/|[?&]v=)([A-Za-z0-9_-]{11})',
  );
  static final RegExp _nonAlnum = RegExp(r'[^\p{L}\p{N}]', unicode: true);
  static final RegExp _metaTag = RegExp(
    r'<meta\s+(?:[^>]*?)property="og:(title|description)"(?:[^>]*?)content="([^"]*)"',
  );
  static final RegExp _metaTagReversed = RegExp(
    r'<meta\s+(?:[^>]*?)content="([^"]*)"(?:[^>]*?)property="og:(title|description)"',
  );

  static String? videoIdFromUrl(String url) {
    final match = _videoId.firstMatch(url.trim());
    return match?.group(1);
  }

  static String normalize(String text) {
    return text.replaceAll(_nonAlnum, '').toLowerCase();
  }

  static String _unescape(String s) {
    return s
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>');
  }

  static Map<String, String> parseOgTags(String html) {
    final out = <String, String>{};
    for (final m in _metaTag.allMatches(html)) {
      out.putIfAbsent(m.group(1)!, () => _unescape(m.group(2)!));
    }
    for (final m in _metaTagReversed.allMatches(html)) {
      out.putIfAbsent(m.group(2)!, () => _unescape(m.group(1)!));
    }
    return out;
  }

  static String? parseConfig(String html, String key) {
    final match = RegExp('"$key":"([^"]+)"').firstMatch(html);
    return match?.group(1);
  }

  static bool looksLikeArtist(String? text) {
    if (text == null || text.isEmpty) return false;
    if (text.length > 60) return false;
    if (text.contains('\n') || text.contains('http')) return false;
    return true;
  }

  static final RegExp _clock = RegExp(r'^(\d+):(\d{2})$');

  static int? parseClock(String text) {
    final match = _clock.firstMatch(text.trim());
    if (match == null) return null;
    return int.parse(match.group(1)!) * 60 + int.parse(match.group(2)!);
  }

  static List<YtMusicSearchSong> parseSearchSongs(String body) {
    final root = jsonDecode(body);
    final songs = <YtMusicSearchSong>[];
    void walk(Object? node) {
      if (node is Map) {
        final item = node['musicResponsiveListItemRenderer'];
        if (item is Map) {
          final song = _readSong(item);
          if (song != null) songs.add(song);
        }
        for (final value in node.values) {
          walk(value);
        }
      } else if (node is List) {
        for (final value in node) {
          walk(value);
        }
      }
    }

    walk(root);
    final cards = <YtMusicSearchSong>[];
    void walkCards(Object? node) {
      if (node is Map) {
        final card = node['musicCardShelfRenderer'];
        if (card is Map) {
          final song = _readCard(card);
          if (song != null) cards.add(song);
        }
        for (final value in node.values) {
          walkCards(value);
        }
      } else if (node is List) {
        for (final value in node) {
          walkCards(value);
        }
      }
    }

    walkCards(root);
    return [...cards, ...songs.where((s) => !cards.any((c) => c.id == s.id))];
  }

  static ({String id, String name})? parseAlbumLink(String nextBody) {
    ({String id, String name})? found;
    void walk(Object? node) {
      if (found != null) return;
      if (node is Map) {
        final run = node['text'];
        final endpoint = node['navigationEndpoint'];
        final browse = endpoint is Map ? endpoint['browseEndpoint'] : null;
        final id = browse is Map ? browse['browseId'] : null;
        if (run is String && id is String && id.startsWith('MPREb_')) {
          found = (id: id, name: run.trim());
          return;
        }
        for (final value in node.values) {
          walk(value);
        }
      } else if (node is List) {
        for (final value in node) {
          walk(value);
        }
      }
    }

    walk(jsonDecode(nextBody));
    return found;
  }

  static YtMusicAlbum? parseAlbum(
    String browseBody, {
    required String id,
    required String fallbackName,
  }) {
    Map? header;
    void walk(Object? node) {
      if (header != null) return;
      if (node is Map) {
        final found = node['musicResponsiveHeaderRenderer'];
        if (found is Map) {
          header = found;
          return;
        }
        for (final value in node.values) {
          walk(value);
        }
      } else if (node is List) {
        for (final value in node) {
          walk(value);
        }
      }
    }

    walk(jsonDecode(browseBody));
    if (header == null) return null;
    final name = _textsOf(header!['title']).firstOrNull ?? fallbackName;
    final subtitle = _textsOf(header!['subtitle']);
    final year = subtitle
        .skip(1)
        .map((t) => RegExp(r'^\d{4}$').firstMatch(t)?.group(0))
        .nonNulls
        .firstOrNull;
    final thumbnails = header!['thumbnail'] as Map? ?? const {};
    final list =
        (thumbnails['musicThumbnailRenderer'] as Map?)?['thumbnail'] as Map?;
    final urls = (list?['thumbnails'] as List?) ?? const [];
    String? coverUrl;
    var best = 0;
    for (final entry in urls) {
      final map = entry as Map? ?? const {};
      final width = (map['width'] as num?)?.toInt() ?? 0;
      final url = map['url'] as String?;
      if (url != null && width > best) {
        best = width;
        coverUrl = url;
      }
    }
    return YtMusicAlbum(
      id: id,
      name: name,
      year: year,
      coverUrl: coverUrl == null ? null : originalCover(coverUrl),
    );
  }

  static String originalCover(String url) {
    final base = url.split('=').first;
    return '$base=$_coverSize';
  }

  static List<String> _textsOf(Object? node) {
    final out = <String>[];
    void walk(Object? n) {
      if (n is Map) {
        final text = n['text'];
        if (text is String && text.isNotEmpty) out.add(text);
        for (final value in n.values) {
          walk(value);
        }
      } else if (n is List) {
        for (final value in n) {
          walk(value);
        }
      }
    }

    walk(node);
    return out;
  }

  static int? parseLengthSeconds(String playerBody) {
    try {
      final details = (jsonDecode(playerBody) as Map)['videoDetails'];
      return int.tryParse((details as Map?)?['lengthSeconds'] as String? ?? '');
    } catch (_) {
      return null;
    }
  }

  static String? _textOf(Object? node) {
    if (node is String) return node;
    if (node is List) {
      return node.map(_textOf).whereType<String>().join();
    }
    if (node is Map) {
      for (final key in ['text', 'simpleText', 'runs']) {
        if (node.containsKey(key)) return _textOf(node[key]);
      }
      return node.values.map(_textOf).whereType<String>().join();
    }
    return null;
  }

  static YtMusicSearchSong? _readSong(Map item) {
    final columns = item['flexColumns'];
    if (columns is! List || columns.length < 2) return null;
    final title = _textOf(columns[0]);
    final subtitle = _textOf(columns[1]) ?? '';
    if (title == null || !subtitle.startsWith('Song')) return null;
    final id = (item['playlistItemData'] as Map?)?['videoId'];
    if (id is! String) return null;
    final separator = subtitle.indexOf(' \u2022 ');
    final artist = separator == -1 ? '' : subtitle.substring(separator + 3);
    return YtMusicSearchSong(
      id,
      title.trim(),
      artist.trim(),
      seconds: _clockIn(columns.skip(2).map(_textOf).whereType<String>()),
    );
  }

  static YtMusicSearchSong? _readCard(Map card) {
    final runs = (card['title'] as Map?)?['runs'];
    final first = runs is List && runs.isNotEmpty ? runs.first : null;
    final title = first is Map ? first['text'] as String? : null;
    final endpoint =
        (first is Map ? first['navigationEndpoint'] : null) ?? card['onTap'];
    final watch = endpoint is Map ? endpoint['watchEndpoint'] : null;
    final id = watch is Map ? watch['videoId'] as String? : null;
    if (title == null || id == null) return null;
    final subtitle = (card['subtitle'] as Map?)?['runs'];
    if (subtitle is! List) return null;
    final texts = subtitle.whereType<Map>().map((r) => '${r['text']}').toList();
    if (texts.isEmpty || texts.first != 'Song') return null;
    return YtMusicSearchSong(
      id,
      title.trim(),
      texts.length > 2 ? texts[2].trim() : '',
      seconds: _clockIn(texts),
    );
  }

  static int? _clockIn(Iterable<String> texts) {
    for (final text in texts) {
      final seconds = parseClock(text);
      if (seconds != null) return seconds;
    }
    return null;
  }

  static int durationScore(int? a, int? b) {
    if (a == null || b == null || a <= 0 || b <= 0) return 0;
    final diff = (a - b).abs();
    if (diff <= 3) return 4;
    if (diff <= 10) return 2;
    return 0;
  }

  static int matchScore(
    YtMusicSearchSong song,
    String title,
    String? artist,
    int? videoSeconds,
    int? songSeconds,
  ) {
    final wantedTitle = normalize(title);
    final songTitle = normalize(song.title);
    if (wantedTitle.isEmpty || songTitle.isEmpty) return 0;
    var score = 0;
    if (songTitle == wantedTitle) {
      score += 3;
    } else if (wantedTitle.length >= 4 &&
        (songTitle.contains(wantedTitle) || wantedTitle.contains(songTitle))) {
      score += 1;
    } else {
      return 0;
    }
    final wantedArtist = artist == null ? '' : normalize(artist);
    final songArtist = normalize(song.artist);
    if (wantedArtist.isNotEmpty) {
      if (songArtist == wantedArtist) {
        score += 3;
      } else if (songArtist.contains(wantedArtist) ||
          wantedArtist.contains(songArtist)) {
        score += 1;
      }
    }
    return score + durationScore(videoSeconds, songSeconds);
  }

  static YtMusicSearchSong? bestMatch(
    List<YtMusicSearchSong> songs,
    String title,
    String? artist, {
    int? videoSeconds,
    Map<String, int> durations = const {},
  }) {
    YtMusicSearchSong? best;
    var bestScore = 0;
    for (final song in songs) {
      final score = matchScore(
        song,
        title,
        artist,
        videoSeconds,
        durations[song.id],
      );
      if (score > bestScore) {
        best = song;
        bestScore = score;
      }
    }
    return bestScore >= minMatchScore ? best : null;
  }

  Future<YtMusicLookup> lookup(
    String videoId,
    YtdlToolPaths tools, {
    void Function(String line)? onLog,
  }) async {
    final page = await fetchPage(videoId);
    final title = page.title;
    if (title == null || title.isEmpty) {
      onLog?.call('YouTube Music: no metadata published for this video');
      return YtMusicLookup.empty;
    }
    final artist = page.artist;
    final songTitle = YtdlService.previewTitle(title: title).title;
    final query = [songTitle, artist].whereType<String>().join(' ');
    onLog?.call(
      'YouTube Music: "$title"${artist == null ? '' : ' by $artist'}',
    );

    final candidates = parseSearchSongs(await search(page, query));
    final known = {for (final c in candidates) c.id: c.seconds};
    final fetched = await durations(page, [
      videoId,
      ...candidates
          .take(_maxCandidates)
          .where((c) => c.seconds == null)
          .map((c) => c.id),
    ]);
    final lengths = {
      for (final e in known.entries)
        if (e.value != null) e.key: e.value!,
      ...fetched,
    };
    final match = bestMatch(
      candidates,
      songTitle,
      artist,
      videoSeconds: lengths[videoId],
      durations: lengths,
    );
    if (match == null) {
      onLog?.call('YouTube Music: no catalog song matches this video');
      return YtMusicLookup(title: title, artist: artist);
    }
    final info = await _ytdl.fetchInfo(
      'https://music.youtube.com/watch?v=${match.id}',
      tools,
    );
    final rawArtists = info['artists'];
    final album = await _album(page, match.id, onLog);
    final song = YtMusicCatalogSong(
      id: match.id,
      track: (info['track'] as String?) ?? match.title,
      artists: rawArtists is List
          ? rawArtists.whereType<String>().where((a) => a.isNotEmpty).toList()
          : [if (match.artist.isNotEmpty) match.artist],
      album: album?.name ?? (info['album'] as String? ?? ''),
      coverUrl: album?.coverUrl,
    );
    onLog?.call(
      'YouTube Music catalog: "${song.track}" by ${song.artists.join(', ')}'
      '${song.album.isEmpty ? '' : ' · album "${song.album}"'}'
      '${song.coverUrl == null ? '' : ' · album cover'}',
    );
    return YtMusicLookup(title: title, artist: artist, song: song);
  }

  Future<YtMusicAlbum?> _album(
    YtMusicPage page,
    String songId,
    void Function(String line)? onLog,
  ) async {
    try {
      final next = await _innertube(page, 'next', {'videoId': songId});
      final link = next.statusCode == 200 ? parseAlbumLink(next.body) : null;
      if (link == null) {
        onLog?.call(
          'YouTube Music: album page unavailable (HTTP ${next.statusCode})',
        );
        return null;
      }
      final browse = await _innertube(page, 'browse', {'browseId': link.id});
      if (browse.statusCode != 200) {
        onLog?.call(
          'YouTube Music: album cover unavailable (HTTP ${browse.statusCode})',
        );
        return null;
      }
      return parseAlbum(browse.body, id: link.id, fallbackName: link.name);
    } catch (e) {
      onLog?.call('YouTube Music: album cover unavailable ($e)');
      return null;
    }
  }

  static bool isImage(List<int> bytes) {
    if (bytes.length < 4) return false;
    final jpeg = bytes[0] == 0xFF && bytes[1] == 0xD8;
    final png = bytes[0] == 0x89 && bytes[1] == 0x50 && bytes[2] == 0x4E;
    return jpeg || png;
  }

  Future<Uint8List?> fetchCover(String url) async {
    try {
      final response = await _client
          .get(Uri.parse(url), headers: const {'User-Agent': _userAgent})
          .timeout(_timeout);
      final bytes = response.bodyBytes;
      if (response.statusCode != 200 || !isImage(bytes)) return null;
      return bytes;
    } catch (_) {
      return null;
    }
  }

  Future<YtMusicPage> fetchPage(String videoId) async {
    const headers = {
      'User-Agent': _userAgent,
      'Accept-Language': 'en-US,en;q=0.9',
      'Cookie': 'CONSENT=YES+cb.20210328-00-p0.en+FX+000',
    };
    final response = await _client
        .get(
          Uri.parse('https://music.youtube.com/watch?v=$videoId'),
          headers: headers,
        )
        .timeout(_timeout);
    if (response.statusCode != 200) {
      throw YtMusicException('YouTube Music responded ${response.statusCode}');
    }
    return YtMusicPage(
      tags: parseOgTags(response.body),
      key: parseConfig(response.body, 'INNERTUBE_API_KEY') ?? _defaultApiKey,
      version:
          parseConfig(response.body, 'INNERTUBE_CLIENT_VERSION') ??
          _defaultClientVersion,
      headers: headers,
    );
  }

  Future<String> search(YtMusicPage page, String query) async {
    final response = await _innertube(page, 'search', {'query': query});
    if (response.statusCode != 200) {
      throw YtMusicException(
        'YouTube Music search: HTTP ${response.statusCode}',
      );
    }
    return response.body;
  }

  Future<Map<String, int>> durations(
    YtMusicPage page,
    List<String> videoIds,
  ) async {
    final results = await Future.wait(
      videoIds.map((id) => _duration(page, id)),
    );
    return {
      for (var i = 0; i < videoIds.length; i++)
        if (results[i] != null) videoIds[i]: results[i]!,
    };
  }

  Future<int?> _duration(YtMusicPage page, String videoId) async {
    try {
      final response = await _innertube(page, 'player', {
        'videoId': videoId,
        'contentCheckOk': true,
        'racyCheckOk': true,
      });
      if (response.statusCode != 200) return null;
      return parseLengthSeconds(response.body);
    } catch (_) {
      return null;
    }
  }

  Future<http.Response> _innertube(
    YtMusicPage page,
    String endpoint,
    Map<String, Object> body,
  ) async {
    http.Response response;
    for (var attempt = 1; ; attempt++) {
      response = await _client
          .post(
            Uri.parse(
              'https://music.youtube.com/youtubei/v1/$endpoint'
              '?prettyPrint=false&key=${page.key}',
            ),
            headers: {
              ...page.headers,
              'Content-Type': 'application/json',
              'Origin': 'https://music.youtube.com',
              'Referer': 'https://music.youtube.com/',
            },
            body: jsonEncode({
              'context': {
                'client': {
                  'clientName': 'WEB_REMIX',
                  'clientVersion': page.version,
                  'hl': 'en',
                  'gl': 'US',
                },
              },
              ...body,
            }),
          )
          .timeout(_timeout);
      if (response.statusCode == 200 || attempt >= 3) return response;
      await Future<void>.delayed(const Duration(seconds: 1));
    }
  }
}
