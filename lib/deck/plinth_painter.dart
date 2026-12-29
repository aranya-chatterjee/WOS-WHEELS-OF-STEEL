import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';

import 'deck_style.dart';

/// The deck's top plate, which fills the whole screen.
class PlinthPainter extends CustomPainter {
  const PlinthPainter(this.color, this.pattern, {this.ambience});
  final Color color;
  final PlinthPattern pattern;

  /// A blurred album cover to glow through instead of the pattern.
  final ui.Image? ambience;

  @override
  void paint(Canvas canvas, Size size) {
    final all = Offset.zero & size;
    canvas.drawRect(all, Paint()..color = color);
    final glow = ambience;
    if (glow != null) {
      final cover = applyBoxFit(
        BoxFit.cover,
        Size(glow.width.toDouble(), glow.height.toDouble()),
        size,
      ).source;
      canvas.drawImageRect(
        glow,
        Alignment.center.inscribe(
          cover,
          Rect.fromLTWH(0, 0, glow.width.toDouble(), glow.height.toDouble()),
        ),
        all,
        Paint()..filterQuality = FilterQuality.high,
      );
      // Settle towards the deck colour where the words are: the bottom of a
      // tall screen, the right of a wide one, and along the top bar.
      final wide = size.width > size.height;
      canvas.drawRect(
        all,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset.zero,
            wide ? Offset(size.width, 0) : Offset(0, size.height),
            [
              for (final a in [.2, .3, .9, .94]) color.withValues(alpha: a),
            ],
            [0, .3, wide ? .62 : .68, 1],
          ),
      );
      canvas.drawRect(
        all,
        Paint()
          ..shader = ui.Gradient.linear(Offset.zero, const Offset(0, 130), [
            color.withValues(alpha: .85),
            color.withValues(alpha: 0),
          ]),
      );
      return;
    }
    const white = Color(0xFFFFFFFF), black = Color(0xFF000000);
    switch (pattern) {
      case PlinthPattern.plain:
        break;
      case PlinthPattern.brushed:
        final p = Paint()..strokeWidth = 1;
        var seed = 7;
        for (var y = 0.0; y < size.height; y += 2) {
          seed = (seed * 1103515245 + 12345) & 0x7fffffff;
          p.color = (seed & 0x1000 == 0 ? white : black).withValues(
            alpha: (seed >> 16 & 15) / 15 * .05,
          );
          canvas.drawLine(Offset(0, y), Offset(size.width, y), p);
        }
      case PlinthPattern.halftone:
        // Dots swell towards the top, and stay clear of the text below.
        final p = Paint()..color = white.withValues(alpha: .28);
        const step = 16.0;
        final reach = size.height * .5;
        for (var row = 0; row * step < reach; row++) {
          final r = 6.4 * (1 - row * step / reach);
          for (var x = row.isEven ? 0.0 : step / 2; x < size.width + step; x += step) {
            canvas.drawCircle(Offset(x, row * step), r, p);
          }
        }
      case PlinthPattern.checker:
        final p = Paint()..color = black.withValues(alpha: .1);
        const s = 34.0;
        for (var y = 0; y * s < size.height; y++) {
          for (var x = y % 2; x * s < size.width; x += 2) {
            canvas.drawRect(Rect.fromLTWH(x * s, y * s, s, s), p);
          }
        }
      case PlinthPattern.chrome:
        canvas.drawRect(
          all,
          Paint()
            ..shader = ui.Gradient.linear(
              all.topLeft,
              all.bottomRight,
              const [
                Color(0xFFF4F7FB),
                Color(0xFF9FB2CC),
                Color(0xFFFFD9EE),
                Color(0xFFB9F0EC),
                Color(0xFFF6F8FC),
                Color(0xFFA9B6CE),
                Color(0xFFE9EEF6),
              ],
              const [0, .18, .34, .5, .62, .8, 1],
            ),
        );
    }
  }

  @override
  bool shouldRepaint(PlinthPainter old) =>
      old.color != color || old.pattern != pattern || old.ambience != ambience;
}
