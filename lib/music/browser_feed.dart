import 'music_connection.dart';

/// Id of YouTube Music in the list of sources, here and in system_media.cpp.
const youtubeSource = 'youtube';

/// Music reported by the browser extension.
abstract class BrowserFeed {
  /// Null whenever the extension isn't connected.
  Stream<MusicUpdate?> get updates;
  void send(String command, [Object? value]);
}
