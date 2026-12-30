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
    final sources = [
      for (final s in (e['sources'] as List? ?? const []).cast<Map<dynamic, dynamic>>())
        MusicSource(s['id'] as String, s['name'] as String, installed: s['installed'] != false),
    ];
    final canSearch = e['canSearch'] == true;
    if (t == null) {
      return MusicUpdate(ConnectionStatus.connected, null, sources, const [], canSearch);
    }
    final upNext = [
      for (final q in (e['upNext'] as List? ?? const []).cast<Map<dynamic, dynamic>>())
        ShelfItem(
          id: q['id'] as String? ?? '',
          title: q['title'] as String? ?? '',
          artist: q['artist'] as String? ?? '',
          source: t['sourceId'] as String? ?? '',
          art: q['art'] as Uint8List?,
        ),
    ];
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
        isAd: t['ad'] == true,
        id: t['id'] as String? ?? '',
        sourceId: t['sourceId'] as String? ?? '',
        canReplay: t['canReplay'] == true,
        updatedAt: now,
      ),
      sources,
      upNext,
      canSearch,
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

  @override
  Future<void> select(String? source) => _commands.invokeMethod('select', source);
  @override
  Future<void> start(String source) => _commands.invokeMethod('start', source);
  @override
  Future<void> playUpNext(ShelfItem item) => _commands.invokeMethod('playUpNext', item.id);
  @override
  Future<bool> playAgain(ShelfItem item) => _find('playAgain', {
    'id': item.id,
    'title': item.title,
    'artist': item.artist,
    'source': item.source,
  });
  @override
  Future<bool> search(String words) => _find('search', words);

  Future<bool> _find(String command, Object what) async =>
      await _commands.invokeMethod<Object?>(command, what) == 'opened';

  @override
  Future<void> install(String source) => _commands.invokeMethod('install', source);

  @override
  Future<String?> report() async {
    try {
      return await _commands.invokeMethod<String>('report');
    } on MissingPluginException {
      return null;
    }
  }

  /// Android only. Keeps the home-screen widget looking like the user's deck.
  static Future<void> setWidgetStyle({required int plinth, required int vinyl, required int ink}) =>
      _commands.invokeMethod('setWidgetStyle', {'plinth': plinth, 'vinyl': vinyl, 'ink': ink});
}
