import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/painting.dart';

enum PlinthPattern { brushed, plain, halftone, checker, chrome }

class DeckFinish {
  const DeckFinish(
    this.id,
    this.name,
    this.plinth,
    this.ink,
    this.accent, [
    this.pattern = PlinthPattern.plain,
    this._light,
  ]);
  final String id, name;

  /// Deck surface, text on it, and the record label, lamp and stickers.
  final Color plinth, ink, accent;
  final PlinthPattern pattern;
  final (Color, Color)? _light;

  /// Colours for the light around the screen.
  (Color, Color) get light => _light ?? (accent, Color.lerp(plinth, const Color(0xFFFFFFFF), .55)!);
}

enum GlowMode {
  off('No glow'),
  calm('Calm'),
  beat('Beat');

  const GlowMode(this.label);
  final String label;
}

enum VinylPattern { solid, splatter, split, swirl, jelly }

class VinylStyle {
  const VinylStyle(
    this.id,
    this.name,
    this.color, [
    this.second,
    this.pattern = VinylPattern.solid,
  ]);
  final String id, name;
  final Color color;

  /// Second colour for patterned pressings.
  final Color? second;
  final VinylPattern pattern;
}

enum StickerPack {
  none('No stickers'),
  stars('Stars'),
  smileys('Smileys'),
  hearts('Hearts'),
  bolts('Bolts');

  const StickerPack(this.label);
  final String label;
}

const _dark = Color(0xFF161218), _light = Color(0xFFFFFBF2);

/// Recoloured from the album cover while music plays; see [finishFromPixels].
const coverFinish = DeckFinish(
  'cover',
  'Match cover',
  Color(0xFFFF6FB0),
  _dark,
  Color(0xFFE5FF3D),
  PlinthPattern.halftone,
);

const finishes = [
  coverFinish,
  DeckFinish('slime', 'Slime', Color(0xFFB8F23A), _dark, Color(0xFFFF3D8B), PlinthPattern.checker),
  DeckFinish(
    'blueberry',
    'Blueberry',
    Color(0xFF2B47FF),
    _light,
    Color(0xFFFFD02E),
    PlinthPattern.halftone,
  ),
  DeckFinish(
    'tangerine',
    'Tangerine',
    Color(0xFFFF7A2F),
    _dark,
    Color(0xFF2B36C9),
    PlinthPattern.checker,
  ),
  DeckFinish('chrome', 'Chrome', Color(0xFFC9D3E0), _dark, Color(0xFFFF4FA3), PlinthPattern.chrome),
  DeckFinish(
    'steel',
    'Steel',
    Color(0xFFB4BABD),
    Color(0xFF15191B),
    Color(0xFFB3261E),
    PlinthPattern.brushed,
  ),
  DeckFinish(
    'midnight',
    'Midnight',
    Color(0xFF1B2430),
    Color(0xFFE6ECF2),
    Color(0xFFFF7A59),
    PlinthPattern.brushed,
  ),
  DeckFinish('pistachio', 'Pistachio', Color(0xFFB9CBA4), Color(0xFF1C2716), Color(0xFF9A2C4B)),
  DeckFinish('oxblood', 'Oxblood', Color(0xFF5A1A22), Color(0xFFF6E3DF), Color(0xFFF2B84B)),
];

const vinyls = [
  VinylStyle('black', 'Black', Color(0xFF141414)),
  VinylStyle('sherbet', 'Sherbet', Color(0xFFFFF0D6), Color(0xFFFF4F7B), VinylPattern.splatter),
  VinylStyle('toxic', 'Toxic', Color(0xFF17191F), Color(0xFFB8F23A), VinylPattern.splatter),
  VinylStyle('split', 'Half & half', Color(0xFFFF5FA2), Color(0xFF3D5BFF), VinylPattern.split),
  VinylStyle('swirl', 'Swirl', Color(0xFFFF8A3C), Color(0xFFFFE28A), VinylPattern.swirl),
  VinylStyle('lagoon', 'Lagoon', Color(0xFF0E5A7A), Color(0xFF5FE3CF), VinylPattern.swirl),
  VinylStyle('jelly', 'Jelly', Color(0xFFFF3D6E), null, VinylPattern.jelly),
  VinylStyle('ice', 'Ice', Color(0xFF7FD4FF), null, VinylPattern.jelly),
  VinylStyle('cobalt', 'Cobalt', Color(0xFF1F3F96)),
  VinylStyle('bone', 'Bone', Color(0xFFD9D2C3)),
];

class DeckStyle {
  const DeckStyle({
    required this.finish,
    required this.vinyl,
    this.stickers = StickerPack.none,
    this.glow = GlowMode.calm,
  });

  /// Unknown ids fall back to the defaults, so old settings never break.
  factory DeckStyle.fromIds(
    String? finish,
    String? vinyl, [
    String? stickers,
    GlowMode glow = GlowMode.calm,
  ]) => DeckStyle(
    finish: finishes.firstWhere((f) => f.id == finish, orElse: () => finishes.first),
    vinyl: vinyls.firstWhere((v) => v.id == vinyl, orElse: () => vinyls.first),
    stickers: StickerPack.values.firstWhere(
      (s) => s.name == stickers,
      orElse: () => StickerPack.stars,
    ),
    glow: glow,
  );

  final DeckFinish finish;
  final VinylStyle vinyl;
  final StickerPack stickers;
  final GlowMode glow;

  DeckStyle copyWith({
    DeckFinish? finish,
    VinylStyle? vinyl,
    StickerPack? stickers,
    GlowMode? glow,
  }) => DeckStyle(
    finish: finish ?? this.finish,
    vinyl: vinyl ?? this.vinyl,
    stickers: stickers ?? this.stickers,
    glow: glow ?? this.glow,
  );
}

double contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (math.max(x, y) + .05) / (math.min(x, y) + .05);
}

/// Turns a cover into a deck that shares its mood: the leading colour, how
/// strong it is, and whether the cover is bright or dark.
/// [rgba] is raw pixel data.
DeckFinish finishFromPixels(Uint8List rgba) {
  const bins = 24;
  final weight = List.filled(bins, 0.0), hue = List.filled(bins, 0.0);
  var vivid = 0.0, brightness = 0.0, pixels = 0;
  for (var i = 0; i + 3 < rgba.length; i += 4) {
    final color = Color.fromARGB(255, rgba[i], rgba[i + 1], rgba[i + 2]);
    final c = HSVColor.fromColor(color);
    final w = c.saturation * c.value;
    final b = (c.hue / 360 * bins).floor() % bins;
    weight[b] += w * w;
    hue[b] += w * w * c.hue;
    vivid += w;
    brightness += color.computeLuminance();
    pixels++;
  }
  if (pixels == 0) return coverFinish;
  vivid /= pixels;
  brightness /= pixels;
  final dark = brightness < .14;
  final grey = vivid < .06;
  var best = 0;
  for (var b = 1; b < bins; b++) {
    if (weight[b] > weight[best]) best = b;
  }
  final h = grey ? 300.0 : hue[best] / weight[best];
  final strength = grey ? .06 : (.3 + vivid * .75).clamp(.3, .9);

  // Step away from mid tones until the text reads well.
  final ink = dark ? _light : _dark;
  var lightness = dark ? .24 : .62;
  late Color plinth;
  do {
    plinth = HSLColor.fromAHSL(1, h, strength, lightness).toColor();
    lightness += dark ? -.02 : .02;
  } while (contrast(plinth, ink) < 6.5 && lightness > .06 && lightness < .92);
  final accent = grey
      ? const Color(0xFFFF3D8B)
      : HSLColor.fromAHSL(1, (h + 165) % 360, .95, dark ? .65 : .55).toColor();
  // The glow uses the cover's own two strongest colours, turned up like lamps.
  var other = -1;
  for (var b = 0; b < bins; b++) {
    final apart = (b - best + bins) % bins;
    if (apart < 2 || apart > bins - 2) continue;
    if (weight[b] > weight[best] * .04 && (other < 0 || weight[b] > weight[other])) other = b;
  }
  Color lamp(double hue, double l) => HSLColor.fromAHSL(1, hue % 360, 1, l).toColor();
  final light = grey
      ? (const Color(0xFFFFFFFF), accent)
      : (
          other < 0 ? lamp(h + 35, .66) : lamp(hue[other] / weight[other], .62),
          lamp(h, dark ? .6 : .74),
        );
  return DeckFinish('cover', 'Match cover', plinth, ink, accent, PlinthPattern.halftone, light);
}
