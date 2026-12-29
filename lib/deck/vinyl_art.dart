import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import 'deck_style.dart';

/// Paints the coloured pressing of a record of radius [r] around the origin.
void paintVinyl(Canvas canvas, double r, VinylStyle v) {
  final base = Paint()..color = v.color;
  final second = v.second ?? v.color;
  final disc = Rect.fromCircle(center: Offset.zero, radius: r);
  switch (v.pattern) {
    case VinylPattern.solid:
      canvas.drawCircle(Offset.zero, r, base);
    case VinylPattern.jelly:
      // See-through: the platter shows, and colour pools at the edge.
      canvas.drawCircle(
        Offset.zero,
        r,
        Paint()
          ..shader = ui.Gradient.radial(
            Offset.zero,
            r,
            [v.color.withValues(alpha: .62), v.color.withValues(alpha: .74), v.color],
            const [0, .8, 1],
          ),
      );
    case VinylPattern.split:
      canvas.drawCircle(Offset.zero, r, base);
      canvas.drawArc(disc, 0, math.pi, true, Paint()..color = second);
    case VinylPattern.splatter:
      canvas.drawCircle(Offset.zero, r, base);
      canvas.save();
      canvas.clipPath(Path()..addOval(disc));
      final random = math.Random(11), p = Paint()..color = second;
      for (var i = 0; i < 130; i++) {
        final a = random.nextDouble() * 2 * math.pi;
        final d = r * (.38 + .62 * math.sqrt(random.nextDouble()));
        final long = r * (.012 + .1 * math.pow(random.nextDouble(), 3));
        canvas.save();
        canvas.rotate(a);
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(d, 0),
            width: long * (1.4 + random.nextDouble() * 1.8),
            height: long * .8,
          ),
          p,
        );
        canvas.restore();
      }
      canvas.restore();
    case VinylPattern.swirl:
      canvas.drawCircle(Offset.zero, r, base);
      canvas.save();
      canvas.clipPath(Path()..addOval(disc));
      for (var arm = 0; arm < 5; arm++) {
        final from = arm * 2 * math.pi / 5;
        final edge = <Offset>[], back = <Offset>[];
        for (var i = 0; i <= 28; i++) {
          final t = i / 28, d = r * (.1 + t);
          final a = from + t * 2.3 + math.sin(t * 7 + arm) * .1;
          final half = .12 + .16 * math.sin(t * math.pi);
          edge.add(Offset.fromDirection(a - half, d));
          back.add(Offset.fromDirection(a + half, d));
        }
        canvas.drawPath(
          Path()..addPolygon([...edge, ...back.reversed], true),
          Paint()..color = second.withValues(alpha: arm.isEven ? .95 : .6),
        );
      }
      canvas.restore();
  }
}

/// One die-cut sticker with a white border, centred on [at].
void paintSticker(
  Canvas canvas,
  StickerPack pack,
  Offset at,
  double size,
  double tilt,
  Color fill,
) {
  if (pack == StickerPack.none) return;
  canvas.save();
  canvas.translate(at.dx, at.dy);
  canvas.rotate(tilt);
  canvas.scale(size / 2);
  final shape = switch (pack) {
    StickerPack.stars => _star(),
    StickerPack.hearts => _heart(),
    StickerPack.bolts => _bolt(),
    _ => Path()..addOval(Rect.fromCircle(center: Offset.zero, radius: .9)),
  };
  final rim = Paint()
    ..color = const Color(0xFFFFFFFF)
    ..style = PaintingStyle.stroke
    ..strokeJoin = StrokeJoin.round
    ..strokeWidth = .3;
  canvas.drawPath(
    shape.shift(const Offset(.04, .09)),
    Paint()
      ..color = const Color(0x40000000)
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = .32,
  );
  canvas.drawPath(shape, rim);
  canvas.drawPath(shape, Paint()..color = fill);
  if (pack == StickerPack.smileys) {
    final ink = Paint()
      ..color = const Color(0xFF161218)
      ..strokeWidth = .13
      ..strokeCap = StrokeCap.round;
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(-.28, -.22), width: .18, height: .36),
      ink,
    );
    canvas.drawOval(Rect.fromCenter(center: const Offset(.28, -.22), width: .18, height: .36), ink);
    canvas.drawArc(
      Rect.fromCircle(center: const Offset(0, .05), radius: .52),
      .3,
      math.pi - .6,
      false,
      ink..style = PaintingStyle.stroke,
    );
  }
  canvas.restore();
}

Path _star() => Path()
  ..addPolygon([
    for (var i = 0; i < 10; i++)
      Offset.fromDirection(-math.pi / 2 + i * math.pi / 5, i.isEven ? .95 : .5),
  ], true);

Path _heart() => Path()
  ..moveTo(0, .85)
  ..cubicTo(-1.5, -.15, -.75, -1.15, 0, -.4)
  ..cubicTo(.75, -1.15, 1.5, -.15, 0, .85)
  ..close();

Path _bolt() => Path()
  ..addPolygon(const [
    Offset(.2, -1),
    Offset(-.6, .15),
    Offset(-.08, .15),
    Offset(-.25, 1),
    Offset(.6, -.25),
    Offset(.08, -.25),
  ], true);
