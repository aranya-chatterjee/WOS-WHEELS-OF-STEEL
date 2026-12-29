import 'dart:ui';

class DeckFinish {
  const DeckFinish(this.id, this.name, this.plinth, this.ink, this.accent);
  final String id, name;

  /// Deck surface, text on it, and the strobe light and active controls.
  final Color plinth, ink, accent;
}

class VinylColor {
  const VinylColor(this.id, this.name, this.color);
  final String id, name;
  final Color color;
}

const finishes = [
  DeckFinish('steel', 'Steel', Color(0xFFB4BABD), Color(0xFF15191B), Color(0xFFB3261E)),
  DeckFinish('midnight', 'Midnight', Color(0xFF1B2430), Color(0xFFE6ECF2), Color(0xFFFF7A59)),
  DeckFinish('pistachio', 'Pistachio', Color(0xFFB9CBA4), Color(0xFF1C2716), Color(0xFF9A2C4B)),
  DeckFinish('signal', 'Signal', Color(0xFFE9B72B), Color(0xFF211A05), Color(0xFF8A1F11)),
  DeckFinish('oxblood', 'Oxblood', Color(0xFF5A1A22), Color(0xFFF6E3DF), Color(0xFFF2B84B)),
];

const vinyls = [
  VinylColor('black', 'Black', Color(0xFF141414)),
  VinylColor('cherry', 'Cherry', Color(0xFF8E1B24)),
  VinylColor('cobalt', 'Cobalt', Color(0xFF1F3F96)),
  VinylColor('moss', 'Moss', Color(0xFF2F5A3A)),
  VinylColor('amber', 'Amber', Color(0xFFB8691B)),
  VinylColor('bone', 'Bone', Color(0xFFD9D2C3)),
];

class DeckStyle {
  const DeckStyle({required this.finish, required this.vinyl});

  /// Unknown ids fall back to the defaults, so old settings never break.
  factory DeckStyle.fromIds(String? finish, String? vinyl) => DeckStyle(
    finish: finishes.firstWhere((f) => f.id == finish, orElse: () => finishes.first),
    vinyl: vinyls.firstWhere((v) => v.id == vinyl, orElse: () => vinyls.first),
  );

  final DeckFinish finish;
  final VinylColor vinyl;
}
