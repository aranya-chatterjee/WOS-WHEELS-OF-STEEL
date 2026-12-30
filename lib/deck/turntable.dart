import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../format.dart';
import '../music/player.dart';
import 'deck_geometry.dart';
import 'deck_painter.dart';
import 'deck_style.dart';

/// The playable deck.
///
/// * Drag the record to move through the song.
/// * Drag the needle onto the record to play from there, or off it to pause.
/// * Swipe the label to change track. Tap the record to play or pause.
class Turntable extends StatefulWidget {
  const Turntable({
    super.key,
    required this.player,
    required this.style,
    required this.preview,
    required this.onRefused,
  });

  final Player player;
  final DeckStyle style;

  /// Position being scrubbed to, so the time readout can follow the finger.
  final ValueNotifier<Duration?> preview;

  /// Called with a short reason when the music app doesn't allow a gesture.
  final ValueChanged<String> onRefused;

  /// One full turn of the record by hand moves this far through the song.
  static const perTurn = Duration(seconds: 12);

  @override
  State<Turntable> createState() => _TurntableState();
}

enum _Grab { none, record, arm, label }

class _Frame extends ChangeNotifier {
  void tick() => notifyListeners();
}

class _TurntableState extends State<Turntable> with SingleTickerProviderStateMixin {
  static const _rpm33 = 100 / 3 / 60 * 2 * math.pi;

  late final Ticker _ticker = createTicker(_onTick);
  final _frame = _Frame();
  Duration _last = Duration.zero;
  double _rotation = 0, _speed = 0;
  double? _arm;
  DeckGeometry _geometry = DeckGeometry(const Size(300, 300));

  _Grab _grab = _Grab.none;
  double _grabOffset = 0, _lastAngle = 0, _swipe = 0;
  int _notch = 0;

  /// Progress through a record change, or null when none is under way.
  double? _swapTime;
  String? _shownTrack;

  Uint8List? _artBytes;
  ui.Image? _art;

  /// Artwork for the next record, held back until the old one is out of sight.
  ui.Image? _nextArt;
  bool _artWaiting = false;

  Player get _player => widget.player;
  bool get _playing => (_player.track?.playing ?? false) && !_player.track!.isAd;

  @override
  void initState() {
    super.initState();
    _player.addListener(_onPlayer);
    _onPlayer();
  }

  @override
  void didUpdateWidget(Turntable old) {
    super.didUpdateWidget(old);
    if (old.player != widget.player) {
      old.player.removeListener(_onPlayer);
      _player.addListener(_onPlayer);
      _onPlayer();
    }
  }

  @override
  void dispose() {
    _player.removeListener(_onPlayer);
    _ticker.dispose();
    _frame.dispose();
    _art?.dispose();
    _nextArt?.dispose();
    super.dispose();
  }

  void _onPlayer() {
    final t = _player.track;
    final id = t == null || t.isAd ? null : '${t.title}|${t.artist}|${t.album}';
    if (id != null && _shownTrack != null && id != _shownTrack) {
      _swapTime = 0;
    }
    _shownTrack = id ?? _shownTrack;
    // Keep the last record's cover through an advertisement.
    if (!(t?.isAd ?? false)) _loadArt(t?.art);
    _wake();
    if (mounted) setState(() {});
  }

  Future<void> _loadArt(Uint8List? bytes) async {
    if (listEquals(bytes, _artBytes)) return;
    _artBytes = bytes;
    ui.Image? image;
    if (bytes != null) {
      try {
        final codec = await ui.instantiateImageCodec(bytes, targetWidth: 512);
        image = (await codec.getNextFrame()).image;
        codec.dispose();
      } catch (_) {
        image = null; // Unreadable artwork: fall back to the printed label.
      }
    }
    if (!mounted || !identical(bytes, _artBytes)) {
      image?.dispose();
      return;
    }
    _nextArt?.dispose();
    _nextArt = image;
    _artWaiting = true;
    if (_swapTime == null || _swapTime! >= _swapMiddle) _showNextArt();
  }

  void _showNextArt() {
    if (!_artWaiting) return;
    _artWaiting = false;
    final old = _art;
    setState(() {
      _art = _nextArt;
      _nextArt = null;
    });
    // The painter may still hold the old image until the next frame is drawn.
    WidgetsBinding.instance.addPostFrameCallback((_) => old?.dispose());
  }

  void _wake() {
    if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  double get _armTarget {
    final preview = widget.preview.value;
    final t = _player.track;
    if (preview != null && t != null && t.seekable) {
      return _geometry.angleForProgress(preview.inMicroseconds / t.duration.inMicroseconds);
    }
    return _playing ? _geometry.angleForProgress(_player.progress) : _geometry.restAngle;
  }

  void _onTick(Duration elapsed) {
    final dt = math.min((elapsed - _last).inMicroseconds / 1e6, .05);
    _last = elapsed;
    final still = MediaQuery.disableAnimationsOf(context);

    final wanted = _playing && _grab != _Grab.record && !still ? _rpm33 : 0.0;
    _speed += (wanted - _speed) * (1 - math.exp(-dt * 5));
    if ((_speed - wanted).abs() < .01) _speed = wanted;
    if (_grab != _Grab.record) _rotation = (_rotation + _speed * dt) % (2 * math.pi);

    if (_swapTime != null) {
      _swapTime = _swapTime! + dt / 1.3;
      if (_swapTime! >= _swapMiddle || still) _showNextArt();
      if (_swapTime! >= 1 || still) _swapTime = null;
    }

    var settled = true;
    if (_grab != _Grab.arm) {
      final target = _armTarget, arm = _arm ?? target;
      final gap = target - arm;
      settled = gap.abs() < .0005;
      _arm = settled || still ? target : arm + gap * (1 - math.exp(-dt * 9));
    }
    _frame.tick();
    if (!_playing && _speed == 0 && settled && _swapTime == null && _grab == _Grab.none) {
      _ticker.stop();
    }
  }

  static const _swapMiddle = .42;

  double get _swap {
    final t = _swapTime;
    if (t == null) return 0;
    if (t < _swapMiddle) return Curves.easeIn.transform(t / _swapMiddle);
    return Curves.easeOutCubic.transform((t - _swapMiddle) / (1 - _swapMiddle)) - 1;
  }

  bool get _lifted => _grab == _Grab.arm || !_playing;

  double _armPointer(Offset p) {
    final d = (p - _geometry.pivot).direction;
    return d < -math.pi / 2 ? d + 2 * math.pi : d;
  }

  void _start(DragStartDetails d) {
    if (_player.track == null) return;
    final p = d.localPosition, arm = _arm ?? _geometry.restAngle;
    if (_geometry.onArm(p, arm)) {
      _grab = _Grab.arm;
      _arm = arm;
      _grabOffset = arm - _armPointer(p);
      HapticFeedback.selectionClick();
    } else if (_geometry.onLabel(p)) {
      _grab = _Grab.label;
      _swipe = 0;
    } else if (_geometry.onRecord(p)) {
      if (!_player.track!.seekable) {
        widget.onRefused("${_sourceName()} doesn't allow moving through this track.");
        return;
      }
      _grab = _Grab.record;
      _lastAngle = (p - _geometry.center).direction;
      widget.preview.value = _player.position;
      _notch = 0;
      HapticFeedback.selectionClick();
    }
    _wake();
  }

  void _update(DragUpdateDetails d) {
    final p = d.localPosition, t = _player.track;
    if (t == null) return;
    switch (_grab) {
      case _Grab.none:
        return;
      case _Grab.label:
        _swipe += d.delta.dx;
      case _Grab.record:
        final a = (p - _geometry.center).direction;
        final turn = math.atan2(math.sin(a - _lastAngle), math.cos(a - _lastAngle));
        _lastAngle = a;
        _rotation += turn;
        final us =
            (widget.preview.value ?? _player.position).inMicroseconds +
            turn / (2 * math.pi) * Turntable.perTurn.inMicroseconds;
        widget.preview.value = Duration(
          microseconds: us.round().clamp(0, t.duration.inMicroseconds),
        );
        final notch = widget.preview.value!.inSeconds;
        if (notch != _notch) {
          _notch = notch;
          HapticFeedback.selectionClick();
        }
      case _Grab.arm:
        _arm = _geometry.clampArm(_armPointer(p) + _grabOffset);
        final at = _geometry.progressForAngle(_arm!);
        widget.preview.value = at == null || !t.seekable ? null : t.duration * at;
    }
  }

  void _end() {
    final grab = _grab, at = widget.preview.value, t = _player.track;
    _grab = _Grab.none;
    widget.preview.value = null;
    if (t == null) return;
    switch (grab) {
      case _Grab.none:
        return;
      case _Grab.label:
        if (_swipe < -36) {
          _skip(next: true);
        } else if (_swipe > 36) {
          _skip(next: false);
        }
      case _Grab.record:
        if (at != null) _player.seek(at);
      case _Grab.arm:
        if (_geometry.progressForAngle(_arm!) == null) {
          if (t.playing) _player.pause();
        } else {
          HapticFeedback.mediumImpact();
          if (at != null) {
            // Stop short of the very end, which would jump to the next track.
            final latest = t.duration - const Duration(seconds: 2);
            _player.seek(at > latest ? latest : at);
          } else if (!t.seekable && t.playing) {
            widget.onRefused("${_sourceName()} doesn't allow moving through this track.");
          }
          if (!t.playing) _player.play();
        }
    }
    _wake();
  }

  void _skip({required bool next}) {
    final t = _player.track!;
    if (next ? t.canSkipNext : t.canSkipPrevious) {
      HapticFeedback.mediumImpact();
      next ? _player.next() : _player.previous();
    } else {
      widget.onRefused("${_sourceName()} doesn't allow skipping right now.");
    }
  }

  String _sourceName() {
    final s = _player.track?.source ?? '';
    return s.isEmpty ? 'Your music app' : s;
  }

  void _tap(TapUpDetails d) {
    final t = _player.track;
    if (t == null || !_geometry.onRecord(d.localPosition)) return;
    t.playing ? _player.pause() : _player.play();
  }

  void _nudge(int seconds) => _player.seek(_player.position + Duration(seconds: seconds));

  @override
  Widget build(BuildContext context) {
    final t = _player.track;
    final seekable = t?.seekable ?? false;
    return Semantics(
      label: 'Turntable',
      value: t == null ? 'Nothing playing' : clock(_player.position),
      increasedValue: seekable ? clock(_player.position + const Duration(seconds: 10)) : null,
      decreasedValue: seekable ? clock(_player.position - const Duration(seconds: 10)) : null,
      onIncrease: seekable ? () => _nudge(10) : null,
      onDecrease: seekable ? () => _nudge(-10) : null,
      child: LayoutBuilder(
        builder: (context, box) {
          final next = DeckGeometry(box.biggest);
          if (next.record != _geometry.record || next.center != _geometry.center) {
            _geometry = next;
            if (_grab == _Grab.none) _arm = _armTarget;
          }
          _geometry = next;
          _arm ??= _armTarget;
          return GestureDetector(
            excludeFromSemantics: true,
            // Judge the grab by where the finger landed, not where it had moved to.
            dragStartBehavior: DragStartBehavior.down,
            onPanStart: _start,
            onPanUpdate: _update,
            onPanEnd: (_) => _end(),
            onPanCancel: _end,
            onTapUp: _tap,
            child: RepaintBoundary(
              child: CustomPaint(
                size: box.biggest,
                painter: DeckPainter(
                  style: widget.style,
                  rotation: () => _rotation,
                  armAngle: () => _arm!,
                  lifted: () => _lifted,
                  lit: _playing,
                  swap: () => _swap,
                  art: _art,
                  repaint: _frame,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
