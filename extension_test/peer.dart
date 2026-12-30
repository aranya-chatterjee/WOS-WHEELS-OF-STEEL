// The app's side of the test: the real server, driven from test.js.
import 'dart:convert';
import 'dart:io';

import 'package:wheels_of_steel/music/browser_server.dart';

void main() {
  final server = BrowserServer();
  server.updates.listen((u) {
    final t = u?.nowPlaying;
    stdout.writeln(
      jsonEncode(
        t == null
            ? null
            : {
                'title': t.title,
                'artist': t.artist,
                'album': t.album,
                'position': t.position.inSeconds,
                'duration': t.duration.inSeconds,
                'playing': t.playing,
                'ad': t.isAd,
                'art': t.art?.length ?? 0,
                'upNext': [
                  for (final q in u!.upNext)
                    '${q.id} ${q.title} (${q.artist}) ${q.art?.length ?? 0}',
                ],
              },
      ),
    );
  });
  stdin.transform(utf8.decoder).transform(const LineSplitter()).listen((line) {
    final m = jsonDecode(line) as Map<String, dynamic>;
    server.send(m['name'] as String, m['value']);
  });
}
