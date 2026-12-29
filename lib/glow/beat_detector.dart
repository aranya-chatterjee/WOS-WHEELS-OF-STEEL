import 'dart:math' as math;

/// A short slice of sound, already boiled down to two loudness figures.
class BeatSample {
  const BeatSample(this.seconds, this.bass, this.level);

  /// How much sound this slice covers.
  final double seconds;

  /// Loudness of the kick and bass range, and of everything. Any scale will do,
  /// as long as it stays the same.
  final double bass, level;
}

class Hit {
  const Hit(this.strength, {this.drop = false});

  /// From .4 for a soft beat to 1 for a hard one.
  final double strength;

  /// The music has just come back much louder than it was.
  final bool drop;
}

/// Finds beats and drops as sound arrives. Works at any volume.
class BeatDetector {
  /// Never faster than three flashes a second, the accepted safety limit for
  /// people with photosensitive epilepsy. Faster songs glow on every other beat.
  static const shortestGap = .34;
  static const _dropRest = 8.0;

  double _time = 0, _peak = 1e-5, _before = 0, _usual = 0;
  double _now = 0, _lately = 0, _overall = 0;
  double _lastHit = -1, _lastDrop = -_dropRest, _heard = 0;

  static double _ease(double from, double to, double seconds, double over) =>
      from + (to - from) * (1 - math.exp(-seconds / over));

  Hit? add(BeatSample s) {
    _time += s.seconds;
    _peak = math.max(math.max(s.bass, 1e-5), _peak * math.pow(.5, s.seconds / 8));
    // Loudness as the ear hears it, measured against the loudest recent bass.
    final now = math.log(1 + 60 * s.bass / _peak) / math.log(61);
    final rise = math.max(0.0, now - _before);
    _before = _ease(_before, now, s.seconds, .09);

    final energy = s.bass + s.level;
    if (energy > 1e-5) _heard += s.seconds;
    // A drop is a quiet passage, compared with the song so far, that ends at once.
    _now = _ease(_now, energy, s.seconds, .05);
    final wasQuiet = _lately < _overall * .8;
    final jumped = _now > _lately * 1.6;
    _lately = _ease(_lately, energy, s.seconds, 1);
    // A plain average until there is enough song to look back on.
    _overall = _ease(_overall, energy, s.seconds, _heard.clamp(.02, 8));

    final bar = .1 + _usual * 1.8;
    _usual = _ease(_usual, rise, s.seconds, 1.2);
    if (rise < bar || _time - _lastHit < shortestGap) return null;
    _lastHit = _time;

    final drop = _heard > 4 && wasQuiet && jumped && _time - _lastDrop > _dropRest;
    if (drop) _lastDrop = _time;
    return Hit((rise * 1.6).clamp(.4, 1.0), drop: drop);
  }
}
