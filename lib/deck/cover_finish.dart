import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import '../music/player.dart';
import 'deck_style.dart';

/// The deck colours for the current album cover, or null without artwork.
class CoverFinish extends ValueNotifier<DeckFinish?> {
  CoverFinish(this._player) : super(null) {
    _player.addListener(_update);
    _update();
  }

  final Player _player;
  Uint8List? _seen;
  bool _gone = false;

  Future<void> _update() async {
    final bytes = _player.track?.art;
    if (listEquals(bytes, _seen)) return;
    _seen = bytes;
    DeckFinish? next;
    if (bytes != null) {
      try {
        final codec = await ui.instantiateImageCodec(bytes, targetWidth: 32, targetHeight: 32);
        final image = (await codec.getNextFrame()).image;
        final data = await image.toByteData();
        image.dispose();
        codec.dispose();
        if (data != null) next = finishFromPixels(data.buffer.asUint8List());
      } catch (_) {
        next = null; // Unreadable artwork: keep the standard colours.
      }
    }
    if (!_gone && identical(bytes, _seen)) value = next;
  }

  @override
  void dispose() {
    _gone = true;
    _player.removeListener(_update);
    super.dispose();
  }
}
