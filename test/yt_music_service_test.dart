import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:subsonic/services/ytdl_service.dart';
import 'package:subsonic/models/song.dart';
import 'package:subsonic/providers/download_provider.dart';
import 'package:subsonic/services/yt_music_service.dart';

Map<String, Object> _column(String text) => {
  'musicResponsiveListItemFlexColumnRenderer': {
    'text': {
      'runs': [
        {'text': text},
      ],
    },
  },
};

Map<String, Object> _item(
  String title,
  String kind,
  String artist, [
  String? id,
]) {
  return {
    'musicResponsiveListItemRenderer': {
      'flexColumns': [
        _column(title),
        {
          'musicResponsiveListItemFlexColumnRenderer': {
            'text': {
              'runs': [
                {'text': kind},
                {'text': ' \u2022 '},
                {'text': artist},
              ],
            },
          },
        },
      ],
      if (id != null) 'playlistItemData': {'videoId': id},
    },
  };
}

Map<String, Object> _topResultCard() => {
  'musicCardShelfRenderer': {
    'title': {
      'runs': [
        {
          'text': 'Stairway to Heaven (Remaster)',
          'navigationEndpoint': {
            'watchEndpoint': {'videoId': 'iXQUu5Dti4g'},
          },
        },
      ],
    },
    'subtitle': {
      'runs': [
        {'text': 'Song'},
        {'text': ' \u2022 '},
        {'text': 'Led Zeppelin'},
        {'text': ' \u2022 '},
        {'text': '8:03'},
      ],
    },
    'onTap': {
      'watchEndpoint': {'videoId': 'iXQUu5Dti4g'},
    },
  },
};

String _searchBody() => jsonEncode({
  'contents': {
    'tabbedSearchResultsRenderer': {
      'tabs': [
        {
          'tabRenderer': {
            'content': {
              'sectionListRenderer': {
                'contents': [
                  {
                    'itemSectionRenderer': {
                      'contents': [_topResultCard()],
                    },
                  },
                  {
                    'musicShelfRenderer': {
                      'contents': [
                        _item(
                          'Stairway to Heaven',
                          'Song',
                          'PRESENCE Led Zeppelin',
                          'LIVEvid001',
                        ),
                        _item(
                          'Led Zeppelin 1975',
                          'Video',
                          'PastowanyKaban',
                          'hyLnp5EFqxY',
                        ),
                        _item(
                          'Stairway to Heaven (Remaster)',
                          'Song',
                          'Led Zeppelin',
                          'iXQUu5Dti4g',
                        ),
                        _item(
                          'Stairway to Heaven',
                          'Song',
                          'Led Zepagain',
                          'GwbcSDO9Eik',
                        ),
                      ],
                    },
                  },
                  {
                    'itemSectionRenderer': {
                      'contents': [_item('No id', 'Song', '')],
                    },
                  },
                ],
              },
            },
          },
        },
      ],
    },
  },
});

const _page = '''
<meta property="og:site_name" content="YouTube Music">
<meta property="og:title" content="Stairway to Heaven">
<meta property="og:description" content="Led Zeppelin">
<meta property="og:video:tag" content="Rock">
<meta name="title" content="Stairway to Heaven">
<script>var ytcfg={{"INNERTUBE_API_KEY":"KEY123","INNERTUBE_CLIENT_VERSION":"1.20261213.16.00"}};</script>
''';

void main() {
  group('videoIdFromUrl', () {
    test('youtube URLs', () {
      expect(
        YtMusicService.videoIdFromUrl('https://youtu.be/QkF3oxziUI4?si=abc'),
        'QkF3oxziUI4',
      );
      expect(
        YtMusicService.videoIdFromUrl(
          'https://www.youtube.com/watch?v=T6hOlik58gg&list=PL1',
        ),
        'T6hOlik58gg',
      );
      expect(
        YtMusicService.videoIdFromUrl('https://youtube.com/shorts/abcDEF12345'),
        'abcDEF12345',
      );
      expect(
        YtMusicService.videoIdFromUrl(
          'https://music.youtube.com/watch?v=QkF3oxziUI4&list=RDabc',
        ),
        'QkF3oxziUI4',
      );
    });

    test('playlists and other sites give null', () {
      expect(
        YtMusicService.videoIdFromUrl(
          'https://www.youtube.com/playlist?list=PL1234567890',
        ),
        isNull,
      );
      expect(YtMusicService.videoIdFromUrl('https://example.com/x'), isNull);
    });
  });

  group('YouTube Music watch page', () {
    test('parses og tags and client config', () {
      final tags = YtMusicService.parseOgTags(_page);
      expect(tags['title'], 'Stairway to Heaven');
      expect(tags['description'], 'Led Zeppelin');
      expect(YtMusicService.parseConfig(_page, 'INNERTUBE_API_KEY'), 'KEY123');
      expect(
        YtMusicService.parseConfig(_page, 'INNERTUBE_CLIENT_VERSION'),
        '1.20261213.16.00',
      );
    });

    test('unescapes html entities', () {
      final tags = YtMusicService.parseOgTags(
        '<meta property="og:description" content="Petite Meller &amp; Marlon">',
      );
      expect(tags['description'], 'Petite Meller & Marlon');
    });

    test('artist heuristics', () {
      expect(YtMusicService.looksLikeArtist('Led Zeppelin'), isTrue);
      expect(YtMusicService.looksLikeArtist(''), isFalse);
      expect(YtMusicService.looksLikeArtist(null), isFalse);
      expect(
        YtMusicService.looksLikeArtist(
          'Microplastics are accumulating in human brains at an alarming rate '
          'https://www.youtube.com/watch?v=0PT5c1z3LL8',
        ),
        isFalse,
      );
    });
  });

  group('catalog search', () {
    final songs = YtMusicService.parseSearchSongs(_searchBody());

    test('reads list rows and the top result card', () {
      expect(songs.map((s) => s.id), [
        'iXQUu5Dti4g',
        'LIVEvid001',
        'GwbcSDO9Eik',
      ]);
      expect(songs.first.title, 'Stairway to Heaven (Remaster)');
      expect(songs.first.artist, 'Led Zeppelin');
      expect(songs.first.seconds, 483);
      expect(songs[1].seconds, isNull);
    });

    test('parses clock durations', () {
      expect(YtMusicService.parseClock('8:03'), 483);
      expect(YtMusicService.parseClock('1:02:03'), isNull);
      expect(YtMusicService.parseClock('Song'), isNull);
    });

    test('prefers exact artist and same duration', () {
      final match = YtMusicService.bestMatch(
        songs,
        'Stairway to Heaven',
        'Led Zeppelin',
        videoSeconds: 483,
        durations: {'iXQUu5Dti4g': 483, 'LIVEvid001': 712, 'GwbcSDO9Eik': 482},
      );
      expect(match?.id, 'iXQUu5Dti4g');
    });

    test('without durations needs exact title and artist', () {
      expect(
        YtMusicService.bestMatch(
          songs,
          'Stairway to Heaven',
          'PRESENCE Led Zeppelin',
        )?.id,
        'LIVEvid001',
      );
      expect(
        YtMusicService.bestMatch(
          songs,
          'Stairway to Heaven (Remaster)',
          'Led Zeppelin',
        )?.id,
        'iXQUu5Dti4g',
      );
      expect(
        YtMusicService.bestMatch(songs, 'Stairway to Heaven', 'Other'),
        isNull,
      );
    });

    test('same duration rescues a title-only match', () {
      final match = YtMusicService.bestMatch(
        songs,
        'Stairway to Heaven',
        'Nobody',
        videoSeconds: 483,
        durations: {'iXQUu5Dti4g': 483},
      );
      expect(match?.id, 'iXQUu5Dti4g');
    });

    test('different duration rejects a weak match', () {
      expect(
        YtMusicService.bestMatch(
          songs,
          'Stairway to Heaven',
          'Led Zeppelin',
          videoSeconds: 200,
          durations: {'iXQUu5Dti4g': 483},
        ),
        isNull,
      );
    });

    test('ignores accents, case and punctuation', () {
      final match = YtMusicService.bestMatch(
        songs,
        'stairway  to heaven!',
        'led zep',
        videoSeconds: 483,
        durations: {'iXQUu5Dti4g': 483},
      );
      expect(match?.id, 'iXQUu5Dti4g');
    });

    test('without artist hint only an exact title counts', () {
      expect(
        YtMusicService.bestMatch(
          songs,
          'Stairway to Heaven',
          null,
          videoSeconds: 483,
          durations: {'GwbcSDO9Eik': 483},
        )?.id,
        'GwbcSDO9Eik',
      );
      expect(YtMusicService.bestMatch(songs, 'Me at the zoo', null), isNull);
    });

    test('duration score', () {
      expect(YtMusicService.durationScore(483, 483), 4);
      expect(YtMusicService.durationScore(483, 485), 4);
      expect(YtMusicService.durationScore(483, 492), 2);
      expect(YtMusicService.durationScore(483, 500), 0);
      expect(YtMusicService.durationScore(483, null), 0);
      expect(YtMusicService.durationScore(null, null), 0);
    });
  });

  group('yt-dlp tag injection', () {
    test('literal title and artist are injected as metadata', () {
      expect(YtdlService.titleArgs('Stairway to Heaven'), [
        '--parse-metadata',
        r' Stairway to Heaven:\s*(?P<title>.+)\s*$',
      ]);
      expect(YtdlService.artistArgs('Petite Meller, Marlon Hoffstadt'), [
        '--parse-metadata',
        r' Petite Meller, Marlon Hoffstadt:\s*(?P<artist>.+)\s*$',
      ]);
    });

    test('catalog album only applies when the video has no album', () {
      expect(YtdlService.albumFallbackArgs('Led Zeppelin IV: Remaster'), [
        '--parse-metadata',
        r'%(album|)s;Led Zeppelin IV\: Remaster:^;(?P<album>.+)$',
      ]);
    });

    test('naming pipeline keeps its order', () {
      final args = YtdlService.namingArgs(YtdlNaming.songTitle);
      expect(args.last, YtdlService.adoptAlbum);
      expect(YtdlService.namingArgs(YtdlNaming.fullTitle), [
        '--parse-metadata',
        YtdlService.albumFromTitle,
        '--parse-metadata',
        YtdlService.adoptAlbum,
      ]);
    });
  });

  group('album cover from the catalog', () {
    test('album link found in the catalog song page', () {
      final body = jsonEncode({
        'contents': {
          'x': [
            {
              'text': 'Led Zeppelin IV (Deluxe Edition)',
              'navigationEndpoint': {
                'browseEndpoint': {'browseId': 'MPREb_Eth3FgRUF5Y'},
              },
            },
          ],
        },
      });
      expect(YtMusicService.parseAlbumLink(body), (
        id: 'MPREb_Eth3FgRUF5Y',
        name: 'Led Zeppelin IV (Deluxe Edition)',
      ));
      expect(YtMusicService.parseAlbumLink('{"contents": {}}'), isNull);
    });

    test('album header gives name, year and largest cover', () {
      final body = jsonEncode({
        'contents': {
          'twoColumnBrowseResultsRenderer': {
            'tabs': [
              {
                'tabRenderer': {
                  'content': {
                    'sectionListRenderer': {
                      'contents': [
                        {
                          'musicResponsiveHeaderRenderer': {
                            'title': {
                              'runs': [
                                {'text': 'Led Zeppelin IV (Deluxe Edition)'},
                              ],
                            },
                            'subtitle': {
                              'runs': [
                                {'text': 'Album'},
                                {'text': ' \u2022 '},
                                {'text': '1971'},
                              ],
                            },
                            'thumbnail': {
                              'musicThumbnailRenderer': {
                                'thumbnail': {
                                  'thumbnails': [
                                    {
                                      'width': 60,
                                      'height': 60,
                                      'url': 'https://yt3.googleusercontent.com/ID=w60-h60-l90-rj',
                                    },
                                    {
                                      'width': 544,
                                      'height': 544,
                                      'url': 'https://yt3.googleusercontent.com/ID=w544-h544-l90-rj',
                                    },
                                  ],
                                },
                              },
                            },
                          },
                        },
                      ],
                    },
                  },
                },
              },
            ],
          },
        },
      });
      final album = YtMusicService.parseAlbum(
        body,
        id: 'MPREb_x',
        fallbackName: 'Fallback',
      )!;
      expect(album.name, 'Led Zeppelin IV (Deluxe Edition)');
      expect(album.year, '1971');
      expect(
        album.coverUrl,
        'https://yt3.googleusercontent.com/ID=w1200-h1200-p',
      );
    });

    test('original cover size', () {
      expect(
        YtMusicService.originalCover(
          'https://lh3.googleusercontent.com/abc=w544-h544-l90-rj',
        ),
        'https://lh3.googleusercontent.com/abc=w1200-h1200-p',
      );
      expect(
        YtMusicService.originalCover('https://lh3.googleusercontent.com/abc'),
        'https://lh3.googleusercontent.com/abc=w1200-h1200-p',
      );
    });

    test('accepts only JPEG or PNG bytes', () {
      expect(YtMusicService.isImage([0xFF, 0xD8, 0xFF, 0xE0]), isTrue);
      expect(YtMusicService.isImage([0x89, 0x50, 0x4E, 0x47]), isTrue);
      expect(YtMusicService.isImage([0x3C, 0x3C, 0x3C, 0x3C]), isFalse);
      expect(YtMusicService.isImage([0xFF]), isFalse);
    });
  });

  group('duplicate check', () {
    const song = Song(
      id: '1',
      title: 'Stairway to Heaven',
      artist: 'Led Zeppelin',
    );
    const remix = Song(
      id: '2',
      title: 'High Forever (Marlon Hoffstadt Remix)',
      artist: 'Petite Meller',
    );

    test('title candidates include the part after "Artist - Song"', () {
      expect(
        DownloadProvider.titleCandidates('Led Zeppelin - Stairway to Heaven'),
        ['Led Zeppelin - Stairway to Heaven', 'Stairway to Heaven'],
      );
      expect(DownloadProvider.titleCandidates('Me at the zoo'), [
        'Me at the zoo',
      ]);
    });

    test('matches ignoring case, accents and punctuation', () {
      expect(
        DownloadProvider.findDuplicate(
          const [song],
          const ['stairway  to heaven!'],
        )?.id,
        '1',
      );
      expect(
        DownloadProvider.findDuplicate(
          const [song],
          DownloadProvider.titleCandidates('Led Zeppelin - Stairway to Heaven'),
        )?.id,
        '1',
      );
    });

    test('different version or song is not a duplicate', () {
      expect(
        DownloadProvider.findDuplicate(const [remix], const ['High Forever']),
        isNull,
      );
      expect(
        DownloadProvider.findDuplicate(const [song], const ['Me at the zoo']),
        isNull,
      );
    });

    test('empty candidates never match', () {
      expect(DownloadProvider.findDuplicate(const [song], const ['']), isNull);
    });
  });
}
