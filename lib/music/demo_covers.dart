import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

/// Draws the sleeves for the demo records, in the order [DemoConnection] plays
/// them. Drawn rather than shipped, so the demo adds nothing to the download.
Future<List<Uint8List>> drawDemoCovers() async => [
  for (final draw in [_soda, _laundry, _jelly, _disco, _lemon, _tigers, _elevator, _grape])
    await _png(draw),
];

const _side = 400.0;

Future<Uint8List> _png(void Function(Canvas) draw) async {
  final recorder = PictureRecorder();
  draw(Canvas(recorder));
  final picture = recorder.endRecording();
  final image = await picture.toImage(_side.toInt(), _side.toInt());
  final data = await image.toByteData(format: ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return data!.buffer.asUint8List();
}

Paint _fill(int color) => Paint()..color = Color(color);

/// A striped sun going down.
void _soda(Canvas c) {
  c.drawPaint(_fill(0xFFFF5A3C));
  c.drawCircle(const Offset(200, 200), 135, _fill(0xFFFFD84D));
  for (var i = 0; i < 6; i++) {
    c.drawRect(Rect.fromLTWH(0, 196 + i * 25, _side, 4 + i * 3), _fill(0xFFFF5A3C));
  }
}

/// A flower with a face, on a green checkerboard.
void _laundry(Canvas c) {
  c.drawPaint(_fill(0xFF14C46B));
  for (var i = 0; i < 64; i++) {
    if ((i + i ~/ 8).isEven) {
      c.drawRect(Rect.fromLTWH(i % 8 * 50, i ~/ 8 * 50, 50, 50), _fill(0xFF0FA95B));
    }
  }
  const mid = Offset(200, 200);
  for (var i = 0; i < 8; i++) {
    c.drawCircle(mid + Offset.fromDirection(i * math.pi / 4, 92), 50, _fill(0xFFFFFFFF));
  }
  c.drawCircle(mid, 78, _fill(0xFFFFD02E));
  c.drawOval(const Rect.fromLTWH(168, 168, 16, 30), _fill(0xFF161218));
  c.drawOval(const Rect.fromLTWH(216, 168, 16, 30), _fill(0xFF161218));
  c.drawArc(
    const Rect.fromLTWH(160, 170, 80, 72),
    .3,
    math.pi - .6,
    false,
    _fill(0xFF161218)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 9,
  );
}

/// A jellyfish glowing in the dark, seen from above.
void _jelly(Canvas c) {
  c.drawPaint(_fill(0xFF080A2B));
  const colors = [0xFF1B1F6B, 0xFF4B3BD6, 0xFF080A2B, 0xFF7FE9FF, 0xFF1B1F6B];
  for (var ring = 0; ring < colors.length; ring++) {
    final path = Path(), size = 180.0 - ring * 34;
    for (var i = 0; i <= 120; i++) {
      final a = i / 120 * 2 * math.pi;
      final p =
          const Offset(200, 200) +
          Offset.fromDirection(a, size + math.sin(a * 5 + ring) * size * .1);
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    c.drawPath(path, _fill(colors[ring]));
  }
}

/// A mirror ball on hot pink.
void _disco(Canvas c) {
  c.drawPaint(_fill(0xFFFF2E93));
  c.drawRect(const Rect.fromLTWH(197, 0, 6, 80), _fill(0xFF161218));
  c.clipPath(Path()..addOval(Rect.fromCircle(center: const Offset(200, 200), radius: 130)));
  c.drawPaint(_fill(0xFF161218));
  const tiles = [0xFFFFE3F1, 0xFFFF9CCB, 0xFFFFFFFF, 0xFFE5FF3D, 0xFFFFC2DF];
  for (var i = 0; i < 100; i++) {
    c.drawRect(
      Rect.fromLTWH(72 + i % 10 * 26, 72 + i ~/ 10 * 26, 22, 22),
      _fill(tiles[(i * 7 + i ~/ 10 * 3) % tiles.length]),
    );
  }
}

/// Half a lemon in a burst of light.
void _lemon(Canvas c) {
  c.drawPaint(_fill(0xFFFFD92E));
  const mid = Offset(200, 200);
  for (var i = 0; i < 12; i++) {
    c.drawPath(
      Path()
        ..moveTo(200, 200)
        ..arcTo(Rect.fromCircle(center: mid, radius: 300), i * math.pi / 6, math.pi / 12, false)
        ..close(),
      _fill(0xFFFFF3A8),
    );
  }
  c.drawCircle(mid, 120, _fill(0xFF2BB673));
  c.drawCircle(mid, 106, _fill(0xFFFFFBE0));
  for (var i = 0; i < 8; i++) {
    c.drawArc(
      Rect.fromCircle(center: mid, radius: 94),
      i * math.pi / 4 + .06,
      math.pi / 4 - .12,
      true,
      _fill(0xFFFFC400),
    );
  }
}

/// Stripes and a pair of eyes.
void _tigers(Canvas c) {
  c.drawPaint(_fill(0xFFFF8A1F));
  for (var i = 0; i < 7; i++) {
    final y = 20.0 + i * 58;
    for (final (from, to) in [(0.0, 130.0), (400.0, 270.0)]) {
      c.drawPath(
        Path()
          ..moveTo(from, y)
          ..lineTo(to, y + 26)
          ..lineTo(from, y + 34)
          ..close(),
        _fill(0xFF161218),
      );
    }
  }
  for (final x in const [160.0, 240.0]) {
    c.drawOval(Rect.fromCenter(center: Offset(x, 190), width: 58, height: 74), _fill(0xFFFFFBF2));
    c.drawOval(Rect.fromCenter(center: Offset(x, 194), width: 16, height: 56), _fill(0xFF161218));
  }
}

/// Floors going by.
void _elevator(Canvas c) {
  const floors = [0xFF0F3D3E, 0xFF1F6F6B, 0xFF4FB3A5, 0xFFA7E0D2, 0xFFFFE8C2, 0xFFFF9E7A];
  for (var i = 0; i < floors.length; i++) {
    c.drawRect(Rect.fromLTWH(0, i * 67.0, _side, 68), _fill(floors[i]));
  }
  c.drawRect(const Rect.fromLTWH(130, 90, 140, 220), _fill(0xFFFFFBF2));
  c.drawRect(const Rect.fromLTWH(140, 100, 58, 210), _fill(0xFF0F3D3E));
  c.drawRect(const Rect.fromLTWH(202, 100, 58, 210), _fill(0xFF0F3D3E));
}

/// A bunch of grapes sending out waves.
void _grape(Canvas c) {
  c.drawPaint(_fill(0xFF5B21B6));
  final wave = _fill(0xFF9F67FF)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 14;
  for (var i = 1; i < 6; i++) {
    c.drawCircle(const Offset(200, 210), 70.0 + i * 42, wave);
  }
  for (var row = 0; row < 4; row++) {
    for (var i = 0; i < 4 - row; i++) {
      final at = Offset(200 + (i - (3 - row) / 2) * 50, 140 + row * 44);
      c.drawCircle(at, 29, _fill(0xFFC8F24A));
      c.drawCircle(at.translate(-8, -9), 7, _fill(0xFFFFFFFF));
    }
  }
  c.drawRect(const Rect.fromLTWH(194, 74, 12, 44), _fill(0xFFC8F24A));
}
