import 'package:flutter/services.dart';

import 'music_connection.dart';
import 'now_playing.dart';

/// Reads and controls whichever app is playing, using the operating system's
/// own media service. The native half lives in `MediaBridge.kt` on Android and
/// `system_media.cpp` on Windows and `SystemMedia.swift` on macOS; all speak the same small protocol.
class SystemConnection implements MusicConnection {
  static const _events = EventChannel('wheels_of_steel/now_playing');
  static const _commands = MethodChannel('wheels_of_steel/commands');

  @override
  late final Stream<MusicUpdate> updates = _events.receiveBroadcastStream().map(
    (e) => parseUpdate(e as Map, DateTime.now()),
  );

  static MusicUpdate parseUpdate(Map<dynamic, dynamic> e, DateTime now) {
    if (e['access'] != true) return const MusicUpdate(ConnectionStatus.needsAccess);
    final t = e['track'] as Map?;
    if (t == null) return const MusicUpdate(ConnectionStatus.connected);
    Duration ms(String key) {
      final v = (t[key] as num?)?.toInt() ?? 0;
      return Duration(milliseconds: v < 0 ? 0 : v);
    }

    return MusicUpdate(
      ConnectionStatus.connected,
      NowPlaying(
        title: t['title'] as String? ?? '',
        artist: t['artist'] as String? ?? '',
        album: t['album'] as String? ?? '',
        source: t['source'] as String? ?? '',
        art: t['art'] as Uint8List?,
        position: ms('position'),
        duration: ms('duration'),
        playing: t['playing'] == true,
        speed: (t['speed'] as num?)?.toDouble() ?? 1,
        canSeek: t['canSeek'] == true,
        canSkipNext: t['canSkipNext'] == true,
        canSkipPrevious: t['canSkipPrevious'] == true,
        updatedAt: now,
      ),
    );
  }

  @override
  Future<void> requestAccess() => _commands.invokeMethod('requestAccess');
  @override
  Future<void> play() => _commands.invokeMethod('play');
  @override
  Future<void> pause() => _commands.invokeMethod('pause');
  @override
  Future<void> next() => _commands.invokeMethod('next');
  @override
  Future<void> previous() => _commands.invokeMethod('previous');
  @override
  Future<void> seek(Duration position) => _commands.invokeMethod('seek', position.inMilliseconds);

  /// Android only. Keeps the home-screen widget looking like the user's deck.
  static Future<void> setWidgetStyle({required int plinth, required int vinyl, required int ink}) =>
      _commands.invokeMethod('setWidgetStyle', {'plinth': plinth, 'vinyl': vinyl, 'ink': ink});
}
