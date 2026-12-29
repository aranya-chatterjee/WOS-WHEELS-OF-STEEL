import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';

import 'deck_geometry.dart';
import 'deck_style.dart';
import 'vinyl_art.dart';

Color _mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;
const _black = Color(0xFF000000), _white = Color(0xFFFFFFFF);

class DeckPainter extends CustomPainter {
  DeckPainter({
    required this.style,
    required this.rotation,
    required this.armAngle,
    required this.lifted,
    required this.lit,
    required this.swap,
    this.art,
    super.repaint,
  });

  final DeckStyle style;
  final ValueGetter<double> rotation, armAngle;

  /// Needle is off the groove, so its shadow separates from the arm.
  final ValueGetter<bool> lifted;

  /// Strobe lamp is on while music plays.
  final bool lit;

  /// Record change: 0 at rest, up to 1 as one record leaves, then -1 back to 0
  /// as the next one lands.
  final ValueGetter<double> swap;
  final ui.Image? art;

  @override
  void paint(Canvas canvas, Size size) {
    final g = DeckGeometry(size);
    final c = g.center, r = g.record;
    final plinth = style.finish.plinth, vinyl = style.vinyl.color;

    canvas.drawCircle(
      c + Offset(0, r * .03),
      g.platter * 1.005,
      Paint()
        ..color = _black.withValues(alpha: .38)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * .05),
    );
    canvas.drawCircle(
      c,
      g.platter,
      Paint()
        ..shader = ui.Gradient.linear(c - Offset(0, g.platter), c + Offset(0, g.platter), const [
          Color(0xFFE3E7E9),
          Color(0xFF7F878B),
        ]),
    );

    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(rotation());

    // Strobe dots around the rim, as on a DJ deck.
    final dot = Paint()..color = const Color(0xFF2A2F31);
    for (var i = 0; i < 90; i++) {
      canvas.drawCircle(Offset.fromDirection(i * math.pi / 45, g.platter * .97), r * .0085, dot);
    }

    canvas.restore();

    // Stickers sit on the plinth, tucked around the platter.
    final accent = style.finish.accent;
    void stick(double x, double y, double size, double tilt, Color fill) =>
        paintSticker(canvas, style.stickers, c + Offset(x, y) * r, r * size, tilt, fill);
    stick(-.86, -.98, .34, -.3, accent);
    stick(1.02, .86, .4, .25, accent);
    stick(.72, 1.04, .22, -.35, _mix(accent, _white, .55));

    canvas.save();
    final away = swap();
    // Records leave to the left and arrive from above, scaling as if handled.
    canvas.translate(
      c.dx - (away > 0 ? size.width * 1.2 * away : 0),
      c.dy + (away < 0 ? size.height * 1.1 * away : 0),
    );
    canvas.scale(1 + away.abs() * .12);
    canvas.save();
    canvas.rotate(rotation());
    paintVinyl(canvas, r, style.vinyl);
    final dark = vinyl.computeLuminance() < .3;
    final groove = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(.5, r * .0022);
    for (var i = 0; i < 46; i++) {
      final gap = i % 11 == 10;
      groove.color = (dark ? _white : _black).withValues(alpha: gap ? .2 : .065);
      canvas.drawCircle(Offset.zero, r * (.42 + i * .0122), groove);
    }

    _label(canvas, g.label);
    canvas.restore();

    // Light stays still while the record turns under it.
    final sheen = dark ? _white : _black;
    canvas.drawCircle(
      Offset.zero,
      r,
      Paint()
        ..shader = ui.Gradient.sweep(
          Offset.zero,
          [
            for (final a in [0.0, .16, 0.0, 0.0, .13, 0.0, 0.0]) sheen.withValues(alpha: a),
          ],
          const [0, .1, .2, .5, .6, .7, 1],
          TileMode.clamp,
          -1.1,
          -1.1 + math.pi * 2,
        ),
    );
    canvas.drawCircle(Offset.zero, r * .022, Paint()..color = const Color(0xFFDDE2E4));
    canvas.restore();

    _arm(canvas, g, plinth);

    // Strobe lamp.
    final lamp = c + Offset(-r * .93, r * .93);
    canvas.drawCircle(lamp, r * .05, Paint()..color = _mix(plinth, _black, .45));
    if (lit) {
      canvas.drawCircle(
        lamp,
        r * .075,
        Paint()
          ..color = style.finish.accent.withValues(alpha: .5)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * .035),
      );
      canvas.drawCircle(lamp, r * .03, Paint()..color = style.finish.accent);
    }
  }

  void _label(Canvas canvas, double r) {
    final rect = Rect.fromCircle(center: Offset.zero, radius: r);
    final image = art;
    if (image == null) {
      canvas.drawCircle(Offset.zero, r, Paint()..color = style.finish.accent);
      final line = Paint()
        ..color = _white.withValues(alpha: .75)
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * .035;
      canvas.drawCircle(Offset.zero, r * .84, line);
      canvas.drawArc(rect.deflate(r * .42), -.9, 1.8, false, line);
      return;
    }
    final side = math.min(image.width, image.height).toDouble();
    canvas.save();
    canvas.clipPath(Path()..addOval(rect));
    canvas.drawImageRect(
      image,
      Rect.fromCenter(center: Offset(image.width / 2, image.height / 2), width: side, height: side),
      rect,
      Paint()..filterQuality = FilterQuality.medium,
    );
    canvas.restore();
  }

  void _arm(Canvas canvas, DeckGeometry g, Color plinth) {
    final r = g.record, pivot = g.pivot, angle = armAngle();
    canvas.drawCircle(pivot, r * .17, Paint()..color = _mix(plinth, _black, .22));
    canvas.drawCircle(pivot, r * .13, Paint()..color = _mix(plinth, _white, .25));

    void stick(Offset at, Color metal, Color shell, [MaskFilter? blur]) {
      canvas.save();
      canvas.translate(at.dx, at.dy);
      canvas.rotate(angle);
      final len = g.armLength;
      final p = Paint()
        ..color = metal
        ..maskFilter = blur
        ..strokeCap = StrokeCap.round
        ..strokeWidth = r * .032;
      canvas.drawLine(Offset(-r * .2, 0), Offset(len * .86, 0), p);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(-r * .2, 0), width: r * .15, height: r * .13),
          Radius.circular(r * .02),
        ),
        Paint()
          ..color = shell
          ..maskFilter = blur,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(len * .83, -r * .042, len + r * .02, r * .042),
          Radius.circular(r * .014),
        ),
        Paint()
          ..color = shell
          ..maskFilter = blur,
      );
      canvas.restore();
    }

    final shadow = _black.withValues(alpha: .35);
    final height = lifted() ? .05 : .018;
    stick(
      pivot + Offset(r * height * .6, r * height),
      shadow,
      shadow,
      MaskFilter.blur(BlurStyle.normal, r * height * .5),
    );
    stick(
      pivot,
      const Color(0xFFE8ECEE),
      plinth.computeLuminance() < .1 ? const Color(0xFF8D979C) : const Color(0xFF22272A),
    );
    canvas.drawCircle(pivot, r * .065, Paint()..color = const Color(0xFF3A4144));
    canvas.drawCircle(pivot, r * .03, Paint()..color = const Color(0xFFC9CFD2));
  }

  @override
  bool shouldRepaint(DeckPainter old) =>
      old.style.finish != style.finish ||
      old.style.vinyl != style.vinyl ||
      old.style.stickers != style.stickers ||
      old.art != art ||
      old.lit != lit;
}
