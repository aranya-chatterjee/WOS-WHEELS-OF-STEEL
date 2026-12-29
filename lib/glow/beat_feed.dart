import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../music/player.dart';
import 'beat_detector.dart';

/// Somewhere to hear the music from. It only listens while subscribed to.
abstract class BeatFeed {
  Stream<BeatSample> get samples;
}

/// What the device itself is playing, measured natively. Only two loudness
/// figures per slice ever reach the app; the sound is never kept.
class SystemBeats implements BeatFeed {
  static const _events = EventChannel('wheels_of_steel/beat');
  static const _commands = MethodChannel('wheels_of_steel/commands');

  /// Android asks the user first. Windows needs no permission.
  bool get asksFirst => defaultTargetPlatform == TargetPlatform.android;

  Future<bool> requestAccess() async =>
      !asksFirst || (await _commands.invokeMethod<bool>('requestSound') ?? false);

  @override
  Stream<BeatSample> get samples => _events.receiveBroadcastStream().map((e) {
    final v = (e as List).cast<double>();
    return BeatSample(v[0], v[1], v[2]);
  });
}

/// Pretend beats for the silent demo records: a kick at each record's tempo,
/// with a quiet bar and then a drop every eight bars.
class DemoBeats implements BeatFeed {
  DemoBeats(this._player);
  final Player _player;
  static const _tempos = {'Peach Soda': 112, 'Neon Laundry': 126, 'Moon Jelly': 88};

  @override
  Stream<BeatSample> get samples => Stream.periodic(const Duration(milliseconds: 25), (_) {
    final beat = _player.position.inMicroseconds / 6e7 * (_tempos[_player.track?.title] ?? 120);
    // Starting three bars from the drop, so nobody waits long for the first.
    final bar = (beat / 4 + 5) % 8;
    if (bar >= 6.5) return const BeatSample(.025, .004, .02);
    final loud = bar < 1 ? 1.0 : .7;
    return BeatSample(.025, loud * math.exp(-(beat % 1) * 7), .25 * loud);
  });
}
