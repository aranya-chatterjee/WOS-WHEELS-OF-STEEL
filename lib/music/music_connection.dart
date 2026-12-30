import 'dart:typed_data';

import 'now_playing.dart';

enum ConnectionStatus {
  /// This device has no working music connection in this version of the app.
  unsupported,

  /// The user still has to grant access.
  needsAccess,

  /// Access is granted. Something may or may not be playing.
  connected,
}

/// A music app the user can choose to play from.
class MusicSource {
  const MusicSource(this.id, this.name, {this.installed = true});
  final String id, name;

  /// Listed even when missing, so people can see it is supported.
  final bool installed;
}

/// A record on the shelf.
class ShelfItem {
  const ShelfItem({
    required this.id,
    required this.title,
    this.artist = '',
    this.source = '',
    this.art,
  });

  /// Whatever the music app needs to find it again. Empty if it can't.
  final String id;
  final String title, artist;

  /// Id of the [MusicSource] it came from.
  final String source;
  final Uint8List? art;
}

class MusicUpdate {
  const MusicUpdate(
    this.status, [
    this.nowPlaying,
    this.sources = const [],
    this.upNext = const [],
    this.canSearch = false,
    this.offerExtension = false,
  ]);
  final ConnectionStatus status;
  final NowPlaying? nowPlaying;

  /// Music apps on this device that we can start.
  final List<MusicSource> sources;

  /// What plays after this, for the apps that tell.
  final List<ShelfItem> upNext;

  /// Whether [MusicConnection.search] can work right now.
  final bool canSearch;

  /// The browser extension would show more of what is playing.
  final bool offerExtension;
}

/// One way of reaching the user's music. Each platform or service supplies its
/// own implementation; the turntable only ever talks to this interface.
abstract class MusicConnection {
  Stream<MusicUpdate> get updates;
  Future<void> requestAccess();
  Future<void> play();
  Future<void> pause();
  Future<void> next();
  Future<void> previous();
  Future<void> seek(Duration position);

  /// Only follow this app from now on, or any app if null.
  Future<void> select(String? source);

  /// Get this app playing, opening it if need be.
  Future<void> start(String source);

  /// Jump to a record from [MusicUpdate.upNext].
  Future<void> playUpNext(ShelfItem item);

  /// Play a record that was on the deck before. True if the music app had to
  /// be opened for the user to pick it.
  Future<bool> playAgain(ShelfItem item);

  /// Find a song, artist or album in the chosen app and play it. True if the
  /// app had to be opened for the user to pick from the results.
  Future<bool> search(String words);

  /// Show where to get an app that isn't installed.
  Future<void> install(String source);

  /// Technical details for a bug report, without any song names. Null if there
  /// are none.
  Future<String?> report();
}
