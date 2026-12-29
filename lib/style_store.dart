import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'deck/deck_style.dart';

/// The user's chosen deck, remembered between launches.
class StyleStore extends ValueNotifier<DeckStyle> {
  StyleStore(this._prefs, {this.onChanged})
    : super(
        DeckStyle.fromIds(
          _prefs.getString('finish'),
          _prefs.getString('vinyl'),
          _prefs.getString('stickers'),
        ),
      ) {
    onChanged?.call(value);
  }

  final SharedPreferences _prefs;
  final void Function(DeckStyle)? onChanged;

  void choose({DeckFinish? finish, VinylStyle? vinyl, StickerPack? stickers}) {
    value = value.copyWith(finish: finish, vinyl: vinyl, stickers: stickers);
    _prefs.setString('finish', value.finish.id);
    _prefs.setString('vinyl', value.vinyl.id);
    _prefs.setString('stickers', value.stickers.name);
    onChanged?.call(value);
  }
}
