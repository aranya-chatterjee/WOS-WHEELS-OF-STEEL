import 'music/music_connection.dart';

/// Stand-ins for lib/desktop.dart in a web page, which can't do any of this.
MusicConnection withBrowser(MusicConnection system) => system;
Future<String> unpackExtension() => throw UnsupportedError('Only on a computer');
