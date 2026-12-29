import 'dart:math' as math;
import 'dart:ui';

/// Where everything sits on the deck, and how the tonearm maps to the song.
/// The arm swings on a real pivot, so the needle tracks an arc over the groove.
class DeckGeometry {
  DeckGeometry(Size size)
    : platter = math.min(size.width / 2.42, size.height / 2.12),
      center = Offset.zero {
    center = Offset(size.width / 2 - platter * .13, size.height / 2);
  }

  /// Radius of the metal platter; the record is slightly smaller.
  final double platter;
  Offset center;

  static const lead = .93, runout = .44, restRadius = 1.17, _armLength = 1.3;

  double get record => platter * .94;
  double get label => record * .36;
  Offset get pivot => center + Offset(record * 1.06, -record * .84);
  double get armLength => record * _armLength;

  double _angleForRadius(double r) {
    final toCenter = center - pivot;
    final d = toCenter.distance, l = armLength, rr = r * record;
    final c = ((d * d + l * l - rr * rr) / (2 * d * l)).clamp(-1.0, 1.0);
    return toCenter.direction - math.acos(c);
  }

  double get restAngle => _angleForRadius(restRadius);
  double angleForProgress(double p) => _angleForRadius(lead - (lead - runout) * p.clamp(0.0, 1.0));

  Offset needleAt(double angle) => pivot + Offset.fromDirection(angle, armLength);

  /// Song progress under the needle, or null when it is off the record.
  double? progressForAngle(double angle) {
    final r = (needleAt(angle) - center).distance / record;
    if (r > 1) return null;
    return ((lead - r) / (lead - runout)).clamp(0.0, 1.0);
  }

  double clampArm(double angle) => angle.clamp(restAngle, angleForProgress(1));

  bool onRecord(Offset p) => (p - center).distance <= record;
  bool onLabel(Offset p) => (p - center).distance <= label;

  /// Generous target around the headshell so the arm is easy to grab.
  bool onArm(Offset p, double angle) {
    final tip = needleAt(angle);
    final a = Offset.lerp(pivot, tip, .55)!;
    final ab = tip - a, ap = p - a;
    final t = ((ap.dx * ab.dx + ap.dy * ab.dy) / ab.distanceSquared).clamp(0.0, 1.0);
    return (p - (a + ab * t)).distance < math.max(24, record * .12);
  }
}
