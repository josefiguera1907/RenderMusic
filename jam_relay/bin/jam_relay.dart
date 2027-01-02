import 'dart:async';
import 'dart:io';

import 'package:jam_relay/jam_relay.dart';

/// `jam_relay` starts the relay; `jam_relay --healthcheck` probes the one that
/// is already running (used by the Docker HEALTHCHECK).
Future<void> main(List<String> args) async {
  final env = Platform.environment;
  final port = int.tryParse(env['JAM_RELAY_PORT'] ?? '') ?? 8787;

  if (args.contains('--healthcheck')) {
    await _healthcheck(port);
    return;
  }

  final relay = JamRelay(
    maxGuests: int.tryParse(env['JAM_RELAY_MAX_GUESTS'] ?? '') ?? 16,
    grace: Duration(
      seconds: int.tryParse(env['JAM_RELAY_GRACE_SECONDS'] ?? '') ?? 30,
    ),
  );
  await relay.start(address: env['JAM_RELAY_ADDRESS'] ?? '0.0.0.0', port: port);
  stdout.writeln('Jam relay listening on port ${relay.port}');

  // Closing every room lets the apps reconnect at once to the new instance.
  Future<void> shutdown(ProcessSignal signal) async {
    await relay.stop();
    exit(0);
  }

  unawaited(ProcessSignal.sigterm.watch().forEach(shutdown));
  unawaited(ProcessSignal.sigint.watch().forEach(shutdown));
}

Future<void> _healthcheck(int port) async {
  const timeout = Duration(seconds: 3);
  try {
    final client = HttpClient();
    final request = await client
        .getUrl(Uri.parse('http://127.0.0.1:$port/healthz'))
        .timeout(timeout);
    final response = await request.close().timeout(timeout);
    client.close(force: true);
    exit(response.statusCode == 200 ? 0 : 1);
  } catch (_) {
    exit(1);
  }
}
