import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:subsonic/models/song.dart';
import 'package:subsonic/services/jam/jam_client.dart';
import 'package:subsonic/services/jam/jam_protocol.dart';
import 'package:subsonic/services/jam/jam_server.dart';

// The relay is exercised together with the real host and guest code. It is a
// separate package: a relative import keeps the app's pubspec untouched.
// ignore: avoid_relative_lib_imports
import '../jam_relay/lib/jam_relay.dart';

const _song = Song(
  id: 's1',
  title: 'Stairway to Heaven',
  artist: 'Led Zeppelin',
  album: 'Led Zeppelin IV',
  duration: 483,
);

Future<void> _until(bool Function() condition) async {
  final deadline = DateTime.now().add(const Duration(seconds: 8));
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) throw StateError('timed out');
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

class _Guest {
  _Guest(
    this.server,
    String relayUrl, {
    String name = 'Bob',
    String hash = 'abc',
    String? token,
  }) : client = JamClient(
         link: JamLink.viaRelay(relayUrl, token ?? server!.token),
         name: name,
         serverHash: hash,
       );

  final JamServer? server;
  final JamClient client;
  final received = <JamMessage>[];
  final statuses = <JamClientStatus>[];
  final welcome = Completer<JamMessage>();

  Future<void> join() async {
    client.status.listen(statuses.add);
    client.messages.listen((m) {
      received.add(m);
      if (!welcome.isCompleted) welcome.complete(m);
    });
    await client.connect();
  }

  bool got(String type) => received.any((m) => m.type == type);

  Future<void> leave() => client.close();
}

void main() {
  late JamRelay relay;
  late String url;

  setUp(() async {
    // Comfortably longer than the host's first reconnect attempt (~1s).
    relay = JamRelay(grace: const Duration(seconds: 4));
    await relay.start(address: '127.0.0.1');
    url = 'ws://127.0.0.1:${relay.port}/jam';
  });

  tearDown(() async {
    await relay.stop();
  });

  group('relay session', () {
    late JamServer server;
    final guests = <_Guest>[];

    setUp(() async {
      server = JamServer(hostName: 'Ana', serverHash: 'abc');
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
      await server.startRelay(url);
    });

    tearDown(() async {
      for (final guest in guests) {
        guest.client.dispose();
      }
      guests.clear();
      await server.stop();
    });

    _Guest newGuest({String name = 'Bob', String hash = 'abc', String? token}) {
      final guest = _Guest(server, url, name: name, hash: hash, token: token);
      guests.add(guest);
      return guest;
    }

    test('guest joins through the relay and messages flow both ways', () async {
      final requests = <String>[];
      JamMember? requester;
      server.onRequest = (member, message) {
        requester = member;
        requests.add(message.type);
      };

      final guest = newGuest();
      await guest.join();
      final first = await guest.welcome.future.timeout(const Duration(seconds: 5));
      expect(first.type, JamMessage.welcome);
      expect(first.payload['you'], 'm1');
      // Relay envelope fields never reach a guest.
      expect(first.payload.containsKey('_to'), isFalse);
      expect(guest.statuses, contains(JamClientStatus.connected));
      expect(relay.roomCount, 1);

      await _until(() => guest.client.pongs > 0);

      guest.client.send(JamMessage(JamMessage.enqueue, {'song': _song.toJson()}));
      await _until(() => requests.contains(JamMessage.enqueue));
      expect(requester?.name, 'Bob');

      server.broadcast(JamMessage(JamMessage.reaction, {'emoji': '🔥', 'from': 'Ana'}));
      await _until(() => guest.got(JamMessage.reaction));

      expect(server.guestCount, 1);
      expect(server.members.map((m) => m.name), containsAll(['Ana', 'Bob']));
      expect(server.port, 0);
      expect(server.relayUrl, url);
    });

    test('a reaction is not echoed to whoever sent it', () async {
      JamMember? sender;
      server.onRequest = (member, message) {
        if (message.type != JamMessage.reaction) return;
        sender = member;
        server.broadcast(message, except: member.id);
      };
      final ana = newGuest(name: 'Ana');
      final bob = newGuest(name: 'Bob');
      await ana.join();
      await bob.join();
      await ana.welcome.future;
      await bob.welcome.future;

      ana.client.send(JamMessage(JamMessage.reaction, {'emoji': '🔥'}));
      await _until(() => bob.got(JamMessage.reaction));
      expect(sender?.name, 'Ana');
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(ana.got(JamMessage.reaction), isFalse);
    });

    test('kick and end reach the guests', () async {
      final guest = newGuest();
      await guest.join();
      await guest.welcome.future;
      server.kick('m1');
      await _until(() => guest.statuses.contains(JamClientStatus.rejected));
      expect(server.guestCount, 0);

      final other = newGuest(name: 'Cara');
      await other.join();
      await other.welcome.future;
      await server.stop();
      await _until(() => other.statuses.contains(JamClientStatus.ended));
    });

    test('a different music server is still refused by the host', () async {
      final guest = newGuest(hash: 'other');
      await guest.join();
      await _until(() => guest.received.isNotEmpty);
      expect(guest.received.first.type, JamMessage.error);
      expect(guest.received.first.payload['message'], 'different-server');
    });

    test('the relay is back after the host loses it, with everybody inside',
        () async {
      final guest = newGuest();
      await guest.join();
      await guest.welcome.future;

      relay.dropHost(server.token);
      await _until(() => !server.isRunning);
      await _until(() => server.isRunning && server.guestCount == 1);

      // The guest never noticed: apart from its own start-up it only sees the
      // host's "welcome" after reconnecting, never a reconnect, a rejection
      // or an end.
      for (final status in guest.statuses) {
        expect(
          status,
          anyOf(JamClientStatus.connecting, JamClientStatus.connected),
        );
      }
      expect(server.members.map((m) => m.name), containsAll(['Ana', 'Bob']));
      server.broadcast(const JamMessage(JamMessage.ended));
      await _until(() => guest.statuses.contains(JamClientStatus.ended));
    });

    test('guests are let down with a reason once the host is really gone',
        () async {
      final guest = newGuest();
      await guest.join();
      await guest.welcome.future;

      relay.dropHost(server.token);
      await _until(() => !server.isRunning);
      await server.stop();

      await _until(() => guest.got(JamMessage.error));
      expect(guest.received.last.payload['message'], 'no-host');
      await _until(() => relay.roomCount == 0);
    });
  });

  group('relay refusals', () {
    test('a guest before any host gets no-host', () async {
      final guest = JamClient(
        link: JamLink.viaRelay(url, 'abcdefgh1234'),
        name: 'Bob',
        serverHash: 'abc',
      );
      final received = <JamMessage>[];
      guest.messages.listen(received.add);
      await guest.connect();
      await _until(() => received.isNotEmpty);
      expect(received.first.type, JamMessage.error);
      expect(received.first.payload['message'], 'no-host');
      guest.dispose();
    });

    test('a malformed room is refused', () async {
      final socket = await WebSocket.connect(JamLink.hostUrl(url, 'x'));
      final first = await socket.first as String;
      expect(JamMessage.parse(first).payload['message'], 'bad-room');
    });

    test('the host decides how many guests fit', () async {
      final host = await WebSocket.connect(
        JamLink.hostUrl(url, 'abcdefgh1234', maxGuests: 1),
      );
      final first = _Guest(null, url, token: 'abcdefgh1234');
      final second = _Guest(null, url, name: 'Cara', token: 'abcdefgh1234');
      await first.join();
      await second.join();
      await _until(() => second.received.isNotEmpty);
      expect(second.received.first.payload['message'], 'room-full');
      expect(first.received, isEmpty);
      await first.leave();
      await second.leave();
      await host.close();
    });
  });

  group('host resume', () {
    test('a host back with its token reclaims the room and its guests',
        () async {
      const token = 'abcdefgh1234';
      final first = JamServer(
        hostName: 'Ana',
        serverHash: 'abc',
        token: token,
      );
      addTearDown(first.stop);
      await first.startRelay(url);

      final guest = _Guest(null, url, token: token);
      addTearDown(guest.leave);
      await guest.join();
      await guest.welcome.future;

      // The page reloads: its socket drops without an "ended".
      relay.dropHost(token);
      await first.stop();
      expect(relay.roomCount, 1);

      final second = JamServer(
        hostName: 'Ana',
        serverHash: 'abc',
        token: token,
      );
      addTearDown(second.stop);
      await second.startRelay(url);
      await _until(() => second.guestCount == 1);
      expect(second.members.map((m) => m.name), containsAll(['Ana', 'Bob']));

      second.broadcast(
        JamMessage(JamMessage.reaction, {'emoji': '🔥', 'from': 'Ana'}),
      );
      await _until(() => guest.got(JamMessage.reaction));
      expect(guest.statuses, isNot(contains(JamClientStatus.reconnecting)));
      expect(guest.statuses, isNot(contains(JamClientStatus.ended)));
    });
  });
}
