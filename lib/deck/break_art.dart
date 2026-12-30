import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';

/// What sits on the deck during an advertisement: a mug of coffee and a packet
/// of cigarettes. The packet is plain on purpose, so it advertises nothing.
class BreakPainter extends CustomPainter {
  BreakPainter({required this.accent, required this.time}) : super(repaint: time);
  final Color accent;

  /// Seconds, for the steam. Hold it still to hold the steam still.
  final ValueListenable<double> time;

  static const _cream = Color(0xFFFFF6E6), _ink = Color(0xFF161218);

  @override
  void paint(Canvas canvas, Size size) {
    final u = math.min(size.width / 3.6, size.height / 2.9);
    canvas.translate(size.width / 2 + u * .12, size.height * .56);
    canvas.scale(u);
    _shadow(canvas, const Rect.fromLTRB(-1.35, .72, .3, 1.0));
    _shadow(canvas, const Rect.fromLTRB(.25, .74, 1.4, .98));
    _packet(canvas);
    _mug(canvas);
    _steam(canvas);
  }

  void _shadow(Canvas canvas, Rect r) => canvas.drawOval(
    r,
    Paint()
      ..color = const Color(0x55000000)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .07),
  );

  void _mug(Canvas canvas) {
    final body = Path()
      ..moveTo(-1.2, -.42)
      ..lineTo(-1.1, .66)
      ..quadraticBezierTo(-1.08, .86, -.86, .88)
      ..lineTo(-.24, .88)
      ..quadraticBezierTo(-.02, .86, 0, .66)
      ..lineTo(.1, -.42)
      ..close();
    // Handle first, so the body overlaps where it joins.
    canvas.drawArc(
      const Rect.fromLTRB(-1.62, -.2, -.92, .56),
      math.pi * .45,
      math.pi * 1.1,
      false,
      Paint()
        ..color = Color.lerp(accent, _ink, .12)!
        ..style = PaintingStyle.stroke
        ..strokeWidth = .17,
    );
    canvas.drawPath(
      body,
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(-1.2, 0),
          const Offset(.1, 0),
          [
            Color.lerp(accent, const Color(0xFFFFFFFF), .25)!,
            accent,
            Color.lerp(accent, _ink, .28)!,
          ],
          const [0, .5, 1],
        ),
    );
    // A smiling record on the front.
    canvas.drawCircle(const Offset(-.55, .28), .3, Paint()..color = _ink);
    canvas.drawCircle(const Offset(-.55, .28), .12, Paint()..color = _cream);
    canvas.drawCircle(const Offset(-.55, .28), .025, Paint()..color = _ink);
    const rim = Rect.fromLTRB(-1.2, -.62, .1, -.22);
    canvas.drawOval(rim, Paint()..color = Color.lerp(accent, const Color(0xFFFFFFFF), .45)!);
    canvas.drawOval(rim.deflate(.07), Paint()..color = const Color(0xFF3B2115));
    canvas.drawArc(
      rim.deflate(.12),
      math.pi * 1.1,
      math.pi * .5,
      false,
      Paint()
        ..color = const Color(0xFF7A4A2E)
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = .035,
    );
  }

  void _packet(Canvas canvas) {
    canvas.save();
    canvas.translate(.84, .3);
    canvas.rotate(.09);
    // Three poking out of the open top.
    for (final (x, h) in const [(-.24, .34), (-.08, .46), (.09, .3)]) {
      final stick = Rect.fromLTRB(x, -.52 - h, x + .13, -.4);
      canvas.drawRRect(
        RRect.fromRectAndRadius(stick, const Radius.circular(.03)),
        Paint()..color = const Color(0xFFFFFFFF),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(x, -.52 - h, x + .13, -.36 - h),
          const Radius.circular(.03),
        ),
        Paint()..color = const Color(0xFFE39A4C),
      );
    }
    final box = RRect.fromRectAndRadius(
      const Rect.fromLTRB(-.42, -.5, .42, .62),
      const Radius.circular(.05),
    );
    canvas.drawRRect(box, Paint()..color = _cream);
    canvas.save();
    canvas.clipRRect(box);
    canvas.drawRect(const Rect.fromLTRB(-.42, -.5, .42, -.22), Paint()..color = accent);
    canvas.drawRect(
      const Rect.fromLTRB(.24, -.5, .42, .62),
      Paint()..color = _ink.withValues(alpha: .1),
    );
    canvas.restore();
    // Pause bars where a brand would go.
    final bar = Paint()..color = _ink;
    for (final x in const [-.17, .05]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(x, .03, .12, .34), const Radius.circular(.03)),
        bar,
      );
    }
    canvas.restore();
  }

  void _steam(Canvas canvas) {
    final t = time.value;
    for (var i = 0; i < 3; i++) {
      final x = -.86 + i * .3, path = Path();
      for (var k = 0; k <= 16; k++) {
        final s = k / 16;
        final p = Offset(x + math.sin(s * 5 - t * 1.8 + i * 1.7) * .09 * (.3 + s), -.5 - s * .72);
        k == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(
        path,
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(0, -.45),
            const Offset(0, -1.25),
            [
              _cream.withValues(alpha: 0),
              _cream.withValues(alpha: .8),
              _cream.withValues(alpha: 0),
            ],
            const [0, .4, 1],
          )
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = .09,
      );
    }
  }

  @override
  bool shouldRepaint(BreakPainter old) => old.accent != accent;
}
