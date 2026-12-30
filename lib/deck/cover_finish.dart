import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import '../music/player.dart';
import 'deck_style.dart';

/// What the current album cover lends the deck.
class CoverMood {
  const CoverMood(this.finish, this.glow);
  final DeckFinish finish;

  /// The cover, blurred until only its light and colour are left.
  final ui.Image glow;
}

/// Follows the player's artwork. Null while there is none.
class CoverFinish extends ValueNotifier<CoverMood?> {
  CoverFinish(this._player) : super(null) {
    _player.addListener(_update);
    _update();
  }

  final Player _player;
  Uint8List? _seen;
  bool _gone = false;

  Future<void> _update() async {
    if (_player.track?.isAd ?? false) return; // Keep the mood through the break.
    final bytes = _player.track?.art;
    if (listEquals(bytes, _seen)) return;
    _seen = bytes;
    CoverMood? next;
    if (bytes != null) {
      try {
        final codec = await ui.instantiateImageCodec(bytes, targetWidth: 32, targetHeight: 32);
        final small = (await codec.getNextFrame()).image;
        final data = await small.toByteData();
        final glow = await _blur(small);
        small.dispose();
        codec.dispose();
        if (data != null) next = CoverMood(finishFromPixels(data.buffer.asUint8List()), glow);
      } catch (_) {
        next = null; // Unreadable artwork: keep the standard colours.
      }
    }
    // Old glows are left to the garbage collector: they are tiny, and may still
    // be on screen fading out.
    if (!_gone && identical(bytes, _seen)) value = next;
  }

  /// Blurs once into a small picture, so nothing has to be blurred per frame.
  static Future<ui.Image> _blur(ui.Image small) async {
    const side = 96.0;
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawImageRect(
      small,
      ui.Rect.fromLTWH(0, 0, small.width.toDouble(), small.height.toDouble()),
      const ui.Rect.fromLTWH(-8, -8, side + 16, side + 16),
      ui.Paint()
        ..filterQuality = ui.FilterQuality.medium
        ..imageFilter = ui.ImageFilter.blur(sigmaX: 9, sigmaY: 9, tileMode: ui.TileMode.clamp),
    );
    final picture = recorder.endRecording();
    final image = await picture.toImage(side.toInt(), side.toInt());
    picture.dispose();
    return image;
  }

  @override
  void dispose() {
    _gone = true;
    _player.removeListener(_update);
    super.dispose();
  }
}
