import 'dart:io';

import 'package:flutter/services.dart';

import 'music/browser_server.dart';
import 'music/combined_connection.dart';
import 'music/music_connection.dart';

/// On Windows and Mac, also listen for the browser extension.
MusicConnection withBrowser(MusicConnection system) => CombinedConnection(
  system,
  BrowserServer(),
  openYouTube: Platform.isMacOS
      ? () async => Process.run('open', ['-g', 'https://music.youtube.com'])
      : null,
);

const _files = ['manifest.json', 'background.js', 'bridge.js', 'page.js', 'icon.png'];

/// Unpacks the extension somewhere the browser can load it from, shows the
/// folder, and returns where it is.
Future<String> unpackExtension() async {
  final home = Platform.environment[Platform.isWindows ? 'USERPROFILE' : 'HOME']!;
  final folder = Directory('$home${Platform.pathSeparator}Wheels of Steel extension');
  await folder.create(recursive: true);
  for (final name in _files) {
    final data = await rootBundle.load('extension/$name');
    await File('${folder.path}${Platform.pathSeparator}$name')
        .writeAsBytes(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
  }
  await Process.start(Platform.isWindows ? 'explorer' : 'open', [folder.path]);
  return folder.path;
}
