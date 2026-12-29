import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'music/system_connection.dart';
import 'music/demo_connection.dart';
import 'music/player.dart';
import 'style_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final android = defaultTargetPlatform == TargetPlatform.android;
  final style = StyleStore(
    await SharedPreferences.getInstance(),
    onChanged: android
        ? (s) => SystemConnection.setWidgetStyle(
            plinth: s.finish.plinth.toARGB32(),
            vinyl: s.vinyl.color.toARGB32(),
            ink: s.finish.ink.toARGB32(),
          )
        : null,
  );
  final windows = defaultTargetPlatform == TargetPlatform.windows;
  // macOS and iOS connections plug in here as they are built.
  final player = Player(
    demo: DemoConnection(),
    device: android || windows ? SystemConnection() : null,
  );
  runApp(WheelsOfSteel(player: player, style: style));
}
