import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/animation.dart';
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

  /// Record change: 0 at rest, up to 1 as one album leaves, then -1 back to 0
  /// as the next arrives and its record slides out.
  final ValueGetter<double> swap;
  final ui.Image? art;

  @override
  void paint(Canvas canvas, Size size) {
    final g = DeckGeometry(size);
    final c = g.center, r = g.record;
    final plinth = style.finish.plinth, vinyl = style.vinyl.color;

    // How far the record sits from its place: 0 out on the deck, 1 back inside
    // the sleeve. Beyond that, sleeve and record travel together.
    final move = swap();
    final away = move > 0 ? move : -move;
    final inside = Curves.easeInOut.transform((away * 2).clamp(0.0, 1.0));
    final travel = (away * 2 - 1).clamp(0.0, 1.0);
    final carry = Offset(size.width * 1.5 * travel * (move > 0 ? -1 : 1), 0);

    canvas.save();
    canvas.translate(carry.dx, carry.dy);
    _sleeve(canvas, g);
    canvas.restore();

    final accent = style.finish.accent;
    void stick(double x, double y, double size, double tilt, Color fill) =>
        paintSticker(canvas, style.stickers, c + Offset(x, y) * r, r * size, tilt, fill);
    stick(1.02, .86, .4, .25, accent);
    stick(.72, 1.04, .22, -.35, _mix(accent, _white, .55));

    final at = Offset.lerp(c, g.sleeveCenter, inside)! + carry;
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.scale(1 - inside * .04);
    canvas.drawCircle(
      Offset(0, r * .04),
      r,
      Paint()
        ..color = _black.withValues(alpha: .45)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * .06),
    );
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

  /// The album cover as a cardboard sleeve, lying behind the record.
  void _sleeve(Canvas canvas, DeckGeometry g) {
    final side = g.sleeveSide, r = g.record;
    canvas.save();
    canvas.translate(g.sleeveCenter.dx, g.sleeveCenter.dy);
    canvas.rotate(-.035);
    final rect = Rect.fromCenter(center: Offset.zero, width: side, height: side);
    final card = RRect.fromRectAndRadius(rect, Radius.circular(r * .025));
    canvas.drawRRect(
      card.shift(Offset(0, r * .05)),
      Paint()
        ..color = _black.withValues(alpha: .4)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * .08),
    );
    canvas.clipRRect(card);
    final image = art;
    if (image != null) {
      _drawCover(canvas, image, rect);
    } else {
      final accent = style.finish.accent;
      canvas.drawRect(rect, Paint()..color = accent);
      final ring = Paint()
        ..color = _mix(accent, _white, .35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = side * .035;
      for (var i = 1; i < 10; i++) {
        canvas.drawCircle(rect.topLeft, side * .13 * i, ring);
      }
    }
    // Worn cardboard edge and a soft fall of light.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.linear(
          rect.topLeft,
          rect.bottomRight,
          [
            _white.withValues(alpha: .16),
            _white.withValues(alpha: 0),
            _black.withValues(alpha: .22),
          ],
          const [0, .45, 1],
        ),
    );
    canvas.drawRRect(
      card,
      Paint()
        ..color = _white.withValues(alpha: .35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * .012,
    );
    canvas.restore();
  }

  void _drawCover(Canvas canvas, ui.Image image, Rect into) {
    final side = math.min(image.width, image.height).toDouble();
    canvas.drawImageRect(
      image,
      Rect.fromCenter(center: Offset(image.width / 2, image.height / 2), width: side, height: side),
      into,
      Paint()..filterQuality = FilterQuality.medium,
    );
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
    canvas.save();
    canvas.clipPath(Path()..addOval(rect));
    _drawCover(canvas, image, rect);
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
