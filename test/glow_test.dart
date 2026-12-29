import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:wheels_of_steel/glow/beat_detector.dart';

/// Runs [seconds] of made-up music through the detector and returns when it
/// fired. [music] gives (bass, level) for a moment in time.
List<(double, Hit)> listen(double seconds, (double, double) Function(double t) music) {
  final detector = BeatDetector(), hits = <(double, Hit)>[];
  for (var t = 0.0; t < seconds; t += .02) {
    final (bass, level) = music(t);
    final hit = detector.add(BeatSample(.02, bass, level));
    if (hit != null) hits.add((t, hit));
  }
  return hits;
}

double kick(double t, double tempo) => math.exp(-(t * tempo / 60 % 1) * 6);

void main() {
  test('finds every beat, close to when it happens, at any volume', () {
    for (final volume in [1.0, .1, .01]) {
      for (final tempo in [80.0, 100.0, 128.0, 160.0]) {
        final hits = listen(
          20,
          (t) => ((.15 + .85 * kick(t, tempo)) * volume, (.3 + .2 * math.sin(t * 9)) * volume),
        );
        final settled = hits.where((h) => h.$1 > 3).toList();
        expect(settled.length, closeTo(17 * tempo / 60, 2), reason: '$tempo at $volume');
        for (final (t, _) in settled) {
          final phase = t * tempo / 60 % 1;
          final off = math.min(phase, 1 - phase) * 60 / tempo;
          expect(off, lessThan(.06), reason: '$tempo at $volume, $t');
        }
      }
    }
  });

  test('never flashes more than three times a second', () {
    final hits = listen(20, (t) => (kick(t, 420), .5));
    for (var i = 1; i < hits.length; i++) {
      expect(hits[i].$1 - hits[i - 1].$1, greaterThanOrEqualTo(1 / 3 - 1e-9));
    }
  });

  test('stays quiet for silence and a steady hum', () {
    expect(listen(10, (_) => (0, 0)), isEmpty);
    expect(listen(10, (_) => (.4, .5)).where((h) => h.$1 > .5), isEmpty);
  });

  test('spots the drop after a quiet passage, and only then', () {
    final hits = listen(30, (t) {
      final quiet = t > 12 && t < 18;
      return quiet ? (.01, .04) : (.1 + .8 * kick(t, 120), .4);
    });
    final drops = hits.where((h) => h.$2.drop).map((h) => h.$1).toList();
    expect(drops, hasLength(1));
    expect(drops.single, closeTo(18, .6));
  });
}
