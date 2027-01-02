// End-to-end check of a deployed Jam relay, with the real host and guest code
// of the app. Run it from the app root after a deploy of the relay or of nginx:
//
//   dart run --packages=.dart_tool/package_config.json jam_relay/tool/e2e.dart
//   dart run --packages=.dart_tool/package_config.json jam_relay/tool/e2e.dart ws://127.0.0.1:8787/jam
//
// Without an argument it uses the app's default relay address.

// This tool runs with the app's package config, so it reaches the app's code
// through relative imports instead of a path dependency on it.
// ignore_for_file: avoid_print, avoid_relative_lib_imports

import 'dart:async';

import '../../lib/models/song.dart';
import '../../lib/services/jam/jam_client.dart';
import '../../lib/services/jam/jam_protocol.dart';
import '../../lib/services/jam/jam_server.dart';

const _song = Song(
  id: 's1',
  title: 'Stairway to Heaven',
  artist: 'Led Zeppelin',
  album: 'Led Zeppelin IV',
  duration: 483,
);

Future<void> _until(bool Function() condition, String what) async {
  final deadline = DateTime.now().add(const Duration(seconds: 10));
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) throw StateError('timed out: $what');
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
}

Future<void> main(List<String> args) async {
  var failures = 0;
  void check(String name, bool ok) {
    print('  [${ok ? 'OK' : 'FALLO'}] $name');
    if (!ok) failures++;
  }

  final relayUrl = args.isEmpty ? JamLink.relayUrl : args.first;
  print('relay: $relayUrl');

  final server = JamServer(hostName: 'Ana', serverHash: 'abc');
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
  try {
    await server.startRelay(relayUrl);
    check('host claims a room through the relay', server.isRunning);
  } catch (e) {
    check('host claims a room through the relay ($e)', false);
    return;
  }
  print('  enlace: ${JamLink.viaRelay(relayUrl, server.token).uri}');

  final guest = JamClient(
    link: JamLink.viaRelay(relayUrl, server.token),
    name: 'Bob',
    serverHash: 'abc',
  );
  final received = <JamMessage>[];
  final statuses = <JamClientStatus>[];
  final welcome = Completer<JamMessage>();
  guest.status.listen(statuses.add);
  guest.messages.listen((m) {
    received.add(m);
    if (!welcome.isCompleted) welcome.complete(m);
  });

  await guest.connect();
  try {
    final first = await welcome.future.timeout(const Duration(seconds: 10));
    check(
      'guest gets a welcome (id ${first.payload['you']})',
      first.type == JamMessage.welcome,
    );
  } on TimeoutException {
    check('guest gets a welcome', false);
  }
  check(
    'guest reaches the connected state',
    statuses.contains(JamClientStatus.connected),
  );
  await _until(() => guest.pongs > 0, 'clock sync pongs');
  check('clock sync round trip ${guest.roundTripMs} ms', guest.roundTripMs < 2000);

  guest.send(JamMessage(JamMessage.enqueue, {'song': _song.toJson()}));
  await _until(() => requests.contains(JamMessage.enqueue), 'enqueue');
  check('guest request reaches the host as ${requester?.name}', requester?.name == 'Bob');

  server.broadcast(JamMessage(JamMessage.reaction, {'emoji': '🔥', 'from': 'Ana'}));
  await _until(
    () => received.any((m) => m.type == JamMessage.reaction),
    'reaction',
  );
  check('host broadcast reaches the guest', true);
  check(
    'relay envelope never reaches the guest',
    !received.any((m) => m.payload.keys.any((k) => k.startsWith('_'))),
  );

  server.kick('m1');
  await _until(() => statuses.contains(JamClientStatus.rejected), 'kick');
  check('kick reaches the guest', true);
  await guest.close();

  final nobody = JamClient(
    link: JamLink.viaRelay(relayUrl, 'abcdefgh1234'),
    name: 'Early',
    serverHash: 'abc',
  );
  final early = <JamMessage>[];
  nobody.messages.listen(early.add);
  await nobody.connect();
  await _until(() => early.isNotEmpty, 'no-host');
  check(
    'room without host is refused with no-host',
    early.first.payload['message'] == 'no-host',
  );
  nobody.dispose();

  await server.stop();
  print(failures == 0 ? 'E2E: TODO OK' : 'E2E: $failures fallo(s)');
}
