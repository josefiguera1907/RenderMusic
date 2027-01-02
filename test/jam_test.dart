import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:subsonic/models/song.dart';
import 'package:subsonic/services/jam/jam_client.dart';
import 'package:subsonic/services/jam/jam_protocol.dart';
import 'package:subsonic/services/jam/jam_server.dart';
import 'package:subsonic/services/jam/jam_socket_exception.dart';
import 'package:subsonic/services/jam/jam_sync.dart';

const _song = Song(
  id: 's1',
  title: 'Stairway to Heaven',
  artist: 'Led Zeppelin',
  album: 'Led Zeppelin IV',
  duration: 483,
);

Future<void> _until(bool Function() condition) async {
  final deadline = DateTime.now().add(const Duration(seconds: 5));
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) throw StateError('timed out');
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

void main() {
  group('protocol', () {
    test('song survives json', () {
      expect(Song.fromJson(_song.toJson()).title, _song.title);
    });

    test('state round trip', () {
      const state = JamState(
        revision: 3,
        hostId: 'host',
        members: [
          JamMember(id: 'host', name: 'Ana', host: true),
          JamMember(id: 'm1', name: 'Bob'),
        ],
        queue: [JamEntry(song: _song, addedBy: 'm1')],
        currentIndex: 0,
        positionMs: 1200,
        playing: true,
        hostTimeMs: 99,
        everyoneControls: false,
        serverHash: 'abc',
      );
      final back = JamState.fromJson(state.toJson());
      expect(back.revision, 3);
      expect(back.members.length, 2);
      expect(back.members.first.host, isTrue);
      expect(back.current?.song.id, 's1');
      expect(back.current?.addedBy, 'm1');
      expect(back.positionMs, 1200);
      expect(back.playing, isTrue);
      expect(back.everyoneControls, isFalse);
      expect(back.member('m1')?.name, 'Bob');
    });

    test('messages encode and parse', () {
      final message = JamMessage(JamMessage.enqueue, {'song': _song.toJson()});
      final back = JamMessage.parse(message.encode());
      expect(back.type, JamMessage.enqueue);
      expect((back.payload['song'] as Map)['id'], 's1');
    });
  });

  group('invite link', () {
    test('builds and parses', () {
      const link = JamLink(
        host: '192.168.1.10',
        port: 43123,
        token: 'abcdefgh1234',
      );
      expect(link.isValid, isTrue);
      expect(JamLink.parse(link.uri)!.host, '192.168.1.10');
      expect(JamLink.parse(link.uri)!.port, 43123);
      expect(JamLink.parse(link.uri)!.token, 'abcdefgh1234');
      expect(
        JamLink.parse('192.168.1.10:43123:abcdefgh1234')?.token,
        'abcdefgh1234',
      );
      expect(JamLink.parse('  https://cdn.example.com/x '), isNull);
      expect(
        JamLink.parse('rendermusic://jam?h=a&p=1&t=short')!.isValid,
        isFalse,
      );
      expect(link.wsUrl, startsWith('ws://192.168.1.10:43123/jam?t='));
    });

    test('server hash ignores case, trailing slash and spaces', () {
      expect(
        JamLink.serverHash(' http://Host:4533/ '),
        JamLink.serverHash('http://host:4533'),
      );
      expect(
        JamLink.serverHash('http://host:4533'),
        isNot(JamLink.serverHash('http://other:4533')),
      );
    });

    test('relay links build and parse', () {
      const relay = 'wss://relay.example.com/jam';
      final link = JamLink.viaRelay(relay, 'abcdefgh1234');
      expect(link.viaRelay, isTrue);
      expect(link.isValid, isTrue);
      expect(link.wsUrl, '$relay?room=abcdefgh1234');
      expect(
        JamLink.hostUrl(relay, 'abcdefgh1234', maxGuests: 8),
        '$relay?room=abcdefgh1234&host=1&max=8',
      );

      final back = JamLink.parse(link.uri)!;
      expect(back.viaRelay, isTrue);
      expect(back.token, 'abcdefgh1234');
      expect(back.relay, relay);

      // Without a relay host in the link the default one is used.
      expect(
        JamLink.parse('rendermusic://jam?r=abcdefgh1234')!.relay,
        JamLink.relayUrl,
      );
      expect(JamLink.parse('rendermusic://jam?r=abcdefgh1234&h=a b'), isNull);
      expect(JamLink.parse('rendermusic://jam?r=short')!.isValid, isFalse);
    });
  });

  group('loopback session', () {
    late JamServer server;

    tearDown(() async {
      await server.stop();
    });

    test('guest joins, syncs clock and exchanges messages', () async {
      server = JamServer(hostName: 'Ana', serverHash: 'abc');
      final requests = <String>[];
      JamMember? requester;
      server.onRequest = (member, message) {
        requester = member;
        requests.add(message.type);
      };
      server.state = const JamState(
        revision: 1,
        hostId: 'host',
        members: [],
        queue: [],
        currentIndex: -1,
        positionMs: 0,
        playing: false,
        hostTimeMs: 0,
        everyoneControls: true,
        serverHash: 'abc',
      );
      await server.start();

      final client = JamClient(
        link: JamLink(
          host: '127.0.0.1',
          port: server.port,
          token: server.token,
        ),
        name: 'Bob',
        serverHash: 'abc',
      );
      final received = <JamMessage>[];
      final statuses = <JamClientStatus>[];
      final welcome = Completer<JamMessage>();
      client.status.listen(statuses.add);
      client.messages.listen((m) {
        received.add(m);
        if (!welcome.isCompleted) welcome.complete(m);
      });

      await client.connect();
      final first = await welcome.future.timeout(const Duration(seconds: 5));
      expect(first.type, JamMessage.welcome);
      expect(first.payload['you'], 'm1');
      expect(
        JamState.fromJson(first.payload['state'] as Map<String, dynamic>)
            .hostId,
        'host',
      );
      expect(statuses, contains(JamClientStatus.connected));

      await _until(() => client.pongs > 0);
      expect(client.roundTripMs, lessThan(1000));
      expect(client.clockOffsetMs.abs(), lessThan(500));

      client.send(JamMessage(JamMessage.enqueue, {'song': _song.toJson()}));
      await _until(() => requests.contains(JamMessage.enqueue));
      expect(requester?.name, 'Bob');

      server.broadcast(
        JamMessage(JamMessage.reaction, {'emoji': '🔥', 'from': 'Ana'}),
      );
      await _until(() => received.any((m) => m.type == JamMessage.reaction));

      expect(server.guestCount, 1);
      expect(server.members.map((m) => m.name), containsAll(['Ana', 'Bob']));

      server.kick('m1');
      await _until(() => statuses.contains(JamClientStatus.rejected));
      expect(server.guestCount, 0);
      await client.close();
    });

    test('different server is rejected with a message', () async {
      server = JamServer(hostName: 'Ana', serverHash: 'abc');
      await server.start();
      final client = JamClient(
        link: JamLink(
          host: '127.0.0.1',
          port: server.port,
          token: server.token,
        ),
        name: 'Bob',
        serverHash: 'other',
      );
      final received = <JamMessage>[];
      client.messages.listen(received.add);
      await client.connect();
      await _until(() => received.isNotEmpty);
      expect(received.first.type, JamMessage.error);
      expect(received.first.payload['message'], 'different-server');
      await client.close();
    });

    test('wrong token cannot connect', () async {
      server = JamServer(hostName: 'Ana', serverHash: 'abc');
      await server.start();
      final client = JamClient(
        link: JamLink(
          host: '127.0.0.1',
          port: server.port,
          token: 'not-the-token',
        ),
        name: 'Bob',
        serverHash: 'abc',
      );
      final statuses = <JamClientStatus>[];
      client.status.listen(statuses.add);
      await client.connect();
      expect(client.isConnected, isFalse);
      expect(statuses.first, JamClientStatus.connecting);
      await _until(() => statuses.contains(JamClientStatus.reconnecting));
      client.dispose();
    });
  });

  group('sync math', () {
    JamState playingAt(int positionMs) => JamState(
      revision: 1,
      hostId: 'host',
      members: const [],
      queue: const [JamEntry(song: _song, addedBy: 'host')],
      currentIndex: 0,
      positionMs: positionMs,
      playing: true,
      hostTimeMs: 1000000,
      everyoneControls: true,
      serverHash: 'abc',
    );

    test('position advances with host time while playing', () {
      expect(JamSync.expectedPositionMs(playingAt(10000), 1000000), 10000);
      expect(JamSync.expectedPositionMs(playingAt(10000), 1005000), 15000);
    });

    test('position is frozen while paused', () {
      final state = JamState.fromJson({
        ...playingAt(7000).toJson(),
        'playing': false,
      });
      expect(JamSync.expectedPositionMs(state, 1090000), 7000);
    });

    test('position never passes the song duration', () {
      expect(JamSync.expectedPositionMs(playingAt(10000), 1600000), 483000);
    });

    test('drift decides between seek, nudge and normal', () {
      expect(JamSync.needsSeek(0), isFalse);
      expect(JamSync.needsSeek(300), isFalse);
      expect(JamSync.needsSeek(400), isTrue);
      expect(JamSync.needsSeek(-400), isTrue);
      expect(JamSync.rateForDrift(0), 1.0);
      expect(JamSync.rateForDrift(60), 1.0);
      expect(JamSync.rateForDrift(-40), 1.0);
      expect(JamSync.rateForDrift(400), 1.0);
      expect(JamSync.rateForDrift(200), closeTo(0.95, 0.0001));
      expect(JamSync.rateForDrift(-200), closeTo(1.05, 0.0001));
      expect(JamSync.rateForDrift(100), closeTo(0.95, 0.0001));
      expect(JamSync.rateForDrift(-1000), 1.0);
    });
  });

  group('connect failures', () {
    const link = JamLink(host: '192.168.1.10', port: 43123, token: 'abcdefgh1234');

    test('a fatal socket error rejects at once and reports the reason',
        () async {
      final client = JamClient(
        link: link,
        name: 'Bob',
        serverHash: 'abc',
        connectSocket: (_) async => throw const JamSocketException(
          'blocked by the browser',
          fatal: true,
        ),
      );
      final statuses = <JamClientStatus>[];
      client.status.listen(statuses.add);
      await client.connect();
      await _until(() => statuses.contains(JamClientStatus.rejected));
      expect(statuses, [JamClientStatus.connecting, JamClientStatus.rejected]);
      expect(client.lastError, 'blocked by the browser');
      expect(client.isConnected, isFalse);
      await client.close();
    });

    test('a transient socket error reports the reason and keeps retrying',
        () async {
      var attempts = 0;
      final client = JamClient(
        link: link,
        name: 'Bob',
        serverHash: 'abc',
        connectSocket: (_) async {
          attempts++;
          throw const JamSocketException('Could not reach the host');
        },
      );
      final statuses = <JamClientStatus>[];
      client.status.listen(statuses.add);
      await client.connect();
      expect(attempts, 1);
      expect(client.lastError, 'Could not reach the host');
      expect(statuses, [JamClientStatus.connecting]);
      await _until(() => attempts >= 2);
      expect(statuses, contains(JamClientStatus.reconnecting));
      expect(statuses, isNot(contains(JamClientStatus.rejected)));
      client.dispose();
    });
  });
}
