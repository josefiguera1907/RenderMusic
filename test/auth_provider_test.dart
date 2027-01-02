import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:subsonic/providers/auth_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the last server address survives a failed login and signing out',
      () async {
    SharedPreferences.setMockInitialValues({});
    final auth = AuthProvider();
    await auth.ready;
    expect(auth.lastServerUrl, isNull);

    await auth.rememberServerUrl('  http://nas:4533/ ');
    expect(auth.lastServerUrl, 'http://nas:4533/');

    // Signing out drops the session and keeps the address.
    await auth.disconnect();
    expect(auth.config, isNull);
    expect(auth.lastServerUrl, 'http://nas:4533/');

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('server_config'), isNull);
    expect(prefs.getString('last_server_url'), 'http://nas:4533/');
  });

  test('an empty address does not replace the remembered one', () async {
    SharedPreferences.setMockInitialValues({});
    final auth = AuthProvider();
    await auth.ready;
    await auth.rememberServerUrl('http://nas:4533');
    await auth.rememberServerUrl('   ');
    expect(auth.lastServerUrl, 'http://nas:4533');
  });

  test('the remembered address is there on the next start', () async {
    SharedPreferences.setMockInitialValues({
      'last_server_url': 'https://rendermusic.lat/navidrome',
    });
    final auth = AuthProvider();
    await auth.ready;
    expect(auth.lastServerUrl, 'https://rendermusic.lat/navidrome');
    expect(auth.config, isNull);
  });

  test('a saved session comes before the remembered address', () async {
    SharedPreferences.setMockInitialValues({
      'last_server_url': 'http://old:4533',
      'server_config':
          '{"url":"http://new:4533","username":"u","password":"p","apiToken":null}',
    });
    final auth = AuthProvider();
    await auth.ready;
    // The connection attempt runs on its own; the address shown is the session's.
    expect(auth.config?.url, 'http://new:4533');
    expect(auth.lastServerUrl, 'http://new:4533');
  });
}
