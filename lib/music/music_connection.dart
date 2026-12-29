import 'now_playing.dart';

enum ConnectionStatus {
  /// This device has no working music connection in this version of the app.
  unsupported,

  /// The user still has to grant access.
  needsAccess,

  /// Access is granted. Something may or may not be playing.
  connected,
}

class MusicUpdate {
  const MusicUpdate(this.status, [this.nowPlaying]);
  final ConnectionStatus status;
  final NowPlaying? nowPlaying;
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
}
