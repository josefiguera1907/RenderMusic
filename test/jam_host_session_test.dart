import 'package:flutter_test/flutter_test.dart';
import 'package:subsonic/models/jam_host_session.dart';
import 'package:subsonic/models/song.dart';

const _songs = [
  Song(
    id: 's1',
    title: 'Stairway to Heaven',
    artist: 'Led Zeppelin',
    album: 'Led Zeppelin IV',
    duration: 483,
  ),
  Song(
    id: 's2',
    title: 'Black Dog',
    artist: 'Led Zeppelin',
    album: 'Led Zeppelin IV',
    duration: 296,
  ),
];

JamHostSession _session({bool playing = true}) => JamHostSession(
  relay: 'wss://rendermusic.lat/jam',
  token: 'abcdefgh1234',
  serverHash: 'abc',
  everyoneControls: false,
  addedBy: {'s1': 'host', 's2': 'm1'},
  queue: _songs,
  index: 1,
  positionMs: 30000,
  playing: playing,
  savedAtMs: 1000000,
);

void main() {
  group('host session', () {
    test('survives json', () {
      final back = JamHostSession.fromJson(_session().toJson());
      expect(back.relay, 'wss://rendermusic.lat/jam');
      expect(back.token, 'abcdefgh1234');
      expect(back.serverHash, 'abc');
      expect(back.everyoneControls, isFalse);
      expect(back.addedBy, {'s1': 'host', 's2': 'm1'});
      expect(back.queue.map((s) => s.id), ['s1', 's2']);
      expect(back.index, 1);
      expect(back.positionMs, 30000);
      expect(back.playing, isTrue);
      expect(back.current?.id, 's2');
    });

    test('position advances with the time that passed while playing', () {
      expect(_session().expectedPositionMs(1000000), 30000);
      expect(_session().expectedPositionMs(1005000), 35000);
    });

    test('position is frozen while paused', () {
      expect(_session(playing: false).expectedPositionMs(1090000), 30000);
    });

    test('position never passes the end of the song', () {
      expect(_session().expectedPositionMs(1600000), 296000);
    });

    test('an empty queue has no current song', () {
      const empty = JamHostSession(
        relay: 'wss://rendermusic.lat/jam',
        token: 'abcdefgh1234',
        serverHash: 'abc',
        everyoneControls: true,
        addedBy: {},
        queue: [],
        index: -1,
        positionMs: 0,
        playing: false,
        savedAtMs: 0,
      );
      expect(empty.current, isNull);
      expect(empty.expectedPositionMs(5000), 0);
    });
  });
}
