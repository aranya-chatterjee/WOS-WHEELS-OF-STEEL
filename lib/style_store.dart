import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'deck/deck_style.dart';

/// The user's chosen deck, remembered between launches.
class StyleStore extends ValueNotifier<DeckStyle> {
  StyleStore(this._prefs, {this.onChanged, GlowMode defaultGlow = GlowMode.calm})
    : super(
        DeckStyle.fromIds(
          _prefs.getString('finish'),
          _prefs.getString('vinyl'),
          _prefs.getString('stickers'),
          GlowMode.values.firstWhere(
            (g) => g.name == _prefs.getString('glow'),
            orElse: () => defaultGlow,
          ),
        ),
      ) {
    onChanged?.call(value);
  }

  final SharedPreferences _prefs;
  final void Function(DeckStyle)? onChanged;

  /// False until the user has picked a glow, so we know whether to offer one.
  bool get glowChosen => _prefs.containsKey('glow');

  void choose({DeckFinish? finish, VinylStyle? vinyl, StickerPack? stickers, GlowMode? glow}) {
    value = value.copyWith(finish: finish, vinyl: vinyl, stickers: stickers, glow: glow);
    if (glow != null) _prefs.setString('glow', glow.name);
    _prefs.setString('finish', value.finish.id);
    _prefs.setString('vinyl', value.vinyl.id);
    _prefs.setString('stickers', value.stickers.name);
    onChanged?.call(value);
  }
}
