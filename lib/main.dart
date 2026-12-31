import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'providers/auth_provider.dart';
import 'providers/player_provider.dart';
import 'providers/library_provider.dart';
import 'providers/download_provider.dart';
import 'providers/jam_provider.dart';

void main() {
  if (!kIsWeb) MediaKit.ensureInitialized();
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(create: (_) => PlayerProvider()),
        ChangeNotifierProvider(create: (_) => LibraryProvider()),
        ChangeNotifierProvider(create: (_) => DownloadProvider()),
        ChangeNotifierProvider(create: (_) => JamProvider()),
      ],
      child: const RenderMusicApp(),
    ),
  );
}
