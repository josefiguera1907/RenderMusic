import 'package:flutter_test/flutter_test.dart';
import 'package:subsonic/services/ytdl_service.dart';

void main() {
  String title(String raw) => YtdlService.previewTitle(title: raw).title;

  group('YouTube junk is removed from song titles', () {
    const cases = [
      ('Canción Bonita (Video Oficial)', 'Canción Bonita'),
      ('Artista - Canción [Letra/Lyrics]', 'Artista - Canción'),
      (
        'Artista - Canción (Official Lyric Video) (4K Remaster)',
        'Artista - Canción',
      ),
      ('Artista - Canción (Vídeo Oficial) (Subtitulado)', 'Artista - Canción'),
      ('Canción - Video Oficial', 'Canción'),
      ('Artista - Canción - Official Music Video', 'Artista - Canción'),
      ('Canción | Lyrics', 'Canción'),
      ('Canción ~ Letra', 'Canción'),
      ('Canción Lyrics', 'Canción'),
      ('Canción Letra', 'Canción'),
      ('Canción Video Oficial', 'Canción'),
      ('Canción (Con Letra)', 'Canción'),
      ('Canción (Audio Oficial)', 'Canción'),
      ('Canción (Sub Español)', 'Canción'),
      ('Canción |', 'Canción'),
      (
        'Rick Astley - Never Gonna Give You Up (Official Video) (4K Remaster)',
        'Rick Astley - Never Gonna Give You Up',
      ),
    ];
    for (final (raw, expected) in cases) {
      test(raw, () => expect(title(raw), expected));
    }
  });

  group('real versions are kept', () {
    const titles = [
      'Beyoncé - Halo (Live)',
      'Canción (Remaster 2011)',
      'Canción (Versión Cumbia)',
      'Canción (En Vivo)',
      'Canción (Español)',
      'Artista - Canción (Remix)',
      'Me at the zoo',
    ];
    for (final raw in titles) {
      test(raw, () => expect(title(raw), raw));
    }
  });

  group('album', () {
    test('comes from the text after the separator', () {
      final r = YtdlService.previewTitle(
        title:
            'High Forever (Marlon Hoffstadt Remix) | '
            'Cyberpunk: Edgerunners 2 (Original Series Soundtrack)',
      );
      expect(r.title, 'High Forever (Marlon Hoffstadt Remix)');
      expect(r.album, 'Cyberpunk: Edgerunners 2 (Original Series Soundtrack)');
    });

    test('is cleaned of junk first', () {
      final r = YtdlService.previewTitle(
        title: 'Artista - Canción (Video Oficial) | Mi Álbum',
      );
      expect(r.title, 'Artista - Canción');
      expect(r.album, 'Mi Álbum');
    });

    test('is ignored when the text after the separator is junk', () {
      final r = YtdlService.previewTitle(
        title: 'Artista - Canción (Official Video) | Video Oficial',
      );
      expect(r.title, 'Artista - Canción');
      expect(r.album, isNull);
    });

    test('published by YouTube wins over the title', () {
      final r = YtdlService.previewTitle(
        title: 'My Song | My Title Album',
        album: 'YouTube Album',
      );
      expect(r.title, 'My Song');
      expect(r.album, 'YouTube Album');
    });

    test('is taken from the title when YouTube publishes none', () {
      final r = YtdlService.previewTitle(
        title: 'My Song | My Title Album',
        album: '',
      );
      expect(r.album, 'My Title Album');
    });

    test('published by YouTube is kept when the title has no separator', () {
      final r = YtdlService.previewTitle(
        title: 'Me at the zoo',
        album: 'Single',
      );
      expect(r.album, 'Single');
    });

    test('full title mode keeps the title but still gets the album', () {
      final r = YtdlService.previewTitle(
        title:
            'High Forever (Marlon Hoffstadt Remix) | Cyberpunk: Edgerunners 2',
        naming: YtdlNaming.fullTitle,
      );
      expect(
        r.title,
        'High Forever (Marlon Hoffstadt Remix) | Cyberpunk: Edgerunners 2',
      );
      expect(r.album, 'Cyberpunk: Edgerunners 2');
    });
  });

  group('track published by YouTube', () {
    test('replaces the video title', () {
      final r = YtdlService.previewTitle(
        title: 'Song - Artist (Official Video)',
        track: 'Song',
      );
      expect(r.title, 'Song');
    });

    test('is ignored when empty', () {
      final r = YtdlService.previewTitle(
        title: 'Canción (Video Oficial)',
        track: '',
      );
      expect(r.title, 'Canción');
    });
  });

  test('naming args follow the pipeline order', () {
    final args = YtdlService.namingArgs(YtdlNaming.songTitle);
    final track = args.indexOf(YtdlService.trackToTitle);
    final fromTitle = args.indexOf(YtdlService.albumFromTitle);
    final cut = args.indexOf(YtdlService.cutSuffix);
    final adopt = args.indexOf(YtdlService.adoptAlbum);
    expect(track, lessThan(fromTitle));
    expect(fromTitle, lessThan(cut));
    expect(cut, lessThan(adopt));
    expect(adopt, args.length - 1);
  });
}
