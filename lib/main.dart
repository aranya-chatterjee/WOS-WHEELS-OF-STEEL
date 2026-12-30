import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'deck/deck_style.dart';
import 'desktop_none.dart' if (dart.library.io) 'desktop.dart';
import 'glow/beat_feed.dart';
import 'music/demo_connection.dart';
import 'music/demo_covers.dart';
import 'music/player.dart';
import 'music/system_connection.dart';
import 'style_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // A browser reports the phone it runs on, but can't reach its music.
  final android = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  final prefs = await SharedPreferences.getInstance();
  final style = StyleStore(
    prefs,
    // Android has to ask before it can hear the music, so it starts calm.
    defaultGlow: android ? GlowMode.calm : GlowMode.beat,
    onChanged: android
        ? (s) => SystemConnection.setWidgetStyle(
            plinth: s.finish.plinth.toARGB32(),
            vinyl: s.vinyl.color.toARGB32(),
            ink: s.finish.ink.toARGB32(),
          )
        : null,
  );
  final windows = !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;
  final macos = !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;
  // The iOS connection plugs in here once it is built.
  final player = Player(
    demo: DemoConnection(covers: drawDemoCovers()),
    device: android
        ? SystemConnection()
        : windows || macos
        ? withBrowser(SystemConnection())
        : null,
    source: prefs.getString('source'),
    onSourceChosen: (id) => id == null ? prefs.remove('source') : prefs.setString('source', id),
  );
  if (kIsWeb) player.play(); // The web version is a showcase, so start spinning.
  runApp(
    WheelsOfSteel(player: player, style: style, beats: android || windows ? SystemBeats() : null),
  );
}
