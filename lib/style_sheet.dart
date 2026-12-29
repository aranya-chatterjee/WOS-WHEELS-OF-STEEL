import 'package:material_ui/material_ui.dart';

import 'deck/deck_style.dart';
import 'deck/plinth_painter.dart';
import 'deck/vinyl_art.dart';
import 'glow/beat_feed.dart';
import 'glow/choose_glow.dart';
import 'style_store.dart';

Future<void> showStyleSheet(BuildContext context, StyleStore store, SystemBeats? beats) =>
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      barrierColor: Colors.transparent, // Keep the deck visible while choosing.
      builder: (context) => ValueListenableBuilder(
        valueListenable: store,
        builder: (context, s, _) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _row('Deck', [
                  for (final f in finishes)
                    _Swatch(
                      f.name,
                      f.id == s.finish.id,
                      () => store.choose(finish: f),
                      _SwatchPainter((c, r) => _deck(c, r, f)),
                    ),
                ]),
                _row('Vinyl', [
                  for (final v in vinyls)
                    _Swatch(
                      v.name,
                      v.id == s.vinyl.id,
                      () => store.choose(vinyl: v),
                      _SwatchPainter((c, r) => _record(c, r, v)),
                    ),
                ]),
                _row('Glow', [
                  for (final g in GlowMode.values)
                    _Swatch(
                      g.label,
                      g == s.glow,
                      () => chooseGlow(context, store, beats, g),
                      _SwatchPainter((c, r) => _glow(c, r, g)),
                    ),
                ]),
                _row('Stickers', [
                  for (final k in StickerPack.values)
                    _Swatch(
                      k.label,
                      k == s.stickers,
                      () => store.choose(stickers: k),
                      _SwatchPainter(
                        (c, r) =>
                            paintSticker(c, k, Offset.zero, r * 1.3, -.15, const Color(0xFFFF4F9A)),
                      ),
                    ),
                ]),
              ],
            ),
          ),
        ),
      ),
    );

Widget _row(String title, List<Widget> items) => Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Text(title, style: const TextStyle(fontFamily: 'BagelFatOne', fontSize: 20)),
    ),
    SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(14, 2, 14, 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: items),
    ),
  ],
);

void _deck(Canvas canvas, double r, DeckFinish f) {
  canvas.save();
  canvas.clipPath(Path()..addOval(Rect.fromCircle(center: Offset.zero, radius: r)));
  canvas.translate(-r, -r);
  canvas.scale(r * 2 / 110); // Show the pattern at a legible size.
  PlinthPainter(f.plinth, f.pattern).paint(canvas, const Size.square(110));
  canvas.restore();
  if (f.id == coverFinish.id) {
    // Colour wheel, since this one takes whatever the cover gives it.
    canvas.drawCircle(
      Offset.zero,
      r,
      Paint()
        ..shader = SweepGradient(
          colors: [
            for (var h = 0; h <= 360; h += 60) HSLColor.fromAHSL(1, h % 360, .88, .62).toColor(),
          ],
        ).createShader(Rect.fromCircle(center: Offset.zero, radius: r)),
    );
  }
}

void _glow(Canvas canvas, double r, GlowMode g) {
  final screen = RRect.fromRectAndRadius(
    Rect.fromCenter(center: Offset.zero, width: r * 1.3, height: r * 1.8),
    Radius.circular(r * .28),
  );
  if (g != GlowMode.off) {
    canvas.drawRRect(
      screen,
      Paint()
        ..color = const Color(0xFFFF4F9A)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * (g == GlowMode.beat ? .3 : .12)),
    );
  }
  canvas.drawRRect(screen, Paint()..color = const Color(0xFF161218));
  if (g == GlowMode.off) return;
  canvas.drawRRect(
    screen,
    Paint()
      ..color = const Color(0xFFFFD02E)
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * (g == GlowMode.beat ? .2 : .08),
  );
}

void _record(Canvas canvas, double r, VinylStyle v) {
  canvas.drawCircle(Offset.zero, r, Paint()..color = const Color(0xFFDDE2E4));
  paintVinyl(canvas, r, v);
  canvas.drawCircle(Offset.zero, r * .3, Paint()..color = const Color(0xFFFFFBF2));
}

class _SwatchPainter extends CustomPainter {
  _SwatchPainter(this.draw);
  final void Function(Canvas canvas, double radius) draw;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width / 2, size.height / 2);
    draw(canvas, size.shortestSide / 2);
  }

  @override
  bool shouldRepaint(_SwatchPainter old) => false;
}

class _Swatch extends StatelessWidget {
  const _Swatch(this.name, this.selected, this.onTap, this.painter);
  final String name;
  final bool selected;
  final VoidCallback onTap;
  final CustomPainter painter;

  @override
  Widget build(BuildContext context) {
    final ink = Theme.of(context).colorScheme.onSurface;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: SizedBox(
            width: 72,
            child: Column(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: selected ? ink : Colors.transparent, width: 3),
                  ),
                  child: CustomPaint(painter: painter, size: const Size.square(38)),
                ),
                Text(name, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
