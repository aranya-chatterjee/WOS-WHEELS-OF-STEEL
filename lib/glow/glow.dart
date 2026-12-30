import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../deck/deck_style.dart';
import '../music/player.dart';
import 'beat_detector.dart';
import 'beat_feed.dart';

/// Light around the edges of the screen that blooms with the music.
///
/// With no beats to follow it breathes slowly instead of pretending.
class Glow extends StatefulWidget {
  const Glow({
    super.key,
    required this.player,
    required this.mode,
    required this.colors,
    this.deviceBeats,
  });

  final Player player;
  final GlowMode mode;
  final (Color, Color) colors;

  /// Null where the app can't hear the music.
  final BeatFeed? deviceBeats;

  @override
  State<Glow> createState() => _GlowState();
}

class _Frame extends ChangeNotifier {
  void tick() => notifyListeners();
}

class _GlowState extends State<Glow> with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static final Future<ui.FragmentProgram> _program = ui.FragmentProgram.fromAsset(
    'shaders/glow.frag',
  );

  late final _ticker = createTicker(_onTick);
  late final _demoBeats = DemoBeats(widget.player);
  final _frame = _Frame();
  ui.FragmentShader? _shader;

  BeatFeed? _feed;
  StreamSubscription<BeatSample>? _sub;
  BeatDetector _detector = BeatDetector();
  bool _visible = true;

  Duration _last = Duration.zero;
  double _time = 0, _presence = 0;

  /// Seconds since anything was heard; after a moment we go back to breathing.
  double _silence = 10;
  double _beatTarget = 0, _beat = 0, _dropTarget = 0, _drop = 0;
  late Color _first = widget.colors.$1, _second = widget.colors.$2;

  bool get _on => widget.mode != GlowMode.off && _playing;
  bool get _playing {
    final t = widget.player.track;
    return t != null && t.playing && !t.isAd;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.player.addListener(_sync);
    _program.then((p) {
      if (mounted) setState(() => _shader = p.fragmentShader());
    }, onError: (Object _) {}); // No shader support: simply no glow.
    _sync();
  }

  @override
  void didUpdateWidget(Glow old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _visible = state == AppLifecycleState.resumed || state == AppLifecycleState.inactive;
    _sync();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.player.removeListener(_sync);
    _sub?.cancel();
    _ticker.dispose();
    _frame.dispose();
    _shader?.dispose();
    super.dispose();
  }

  /// Listens only while there is something to show, to save battery.
  void _sync() {
    final wanted = _on && _visible && widget.mode == GlowMode.beat
        ? (widget.player.isDemo ? _demoBeats : widget.deviceBeats)
        : null;
    if (wanted != _feed) {
      _sub?.cancel();
      _feed = wanted;
      _detector = BeatDetector();
      _silence = 10;
      _sub = wanted?.samples.listen(_onSample, onError: (Object _) => _silence = 10);
    }
    if (_on && !_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _onSample(BeatSample s) {
    if (s.level > 1e-4 || s.bass > 1e-4) {
      _silence = 0;
    }
    final hit = _detector.add(s);
    if (hit == null) return;
    _beatTarget = math.max(_beatTarget, hit.strength);
    if (hit.drop) _dropTarget = 1;
  }

  void _onTick(Duration elapsed) {
    final dt = math.min((elapsed - _last).inMicroseconds / 1e6, .05);
    _last = elapsed;
    double ease(double from, double to, double over) =>
        from + (to - from) * (1 - math.exp(-dt / over));

    _presence = ease(_presence, _on ? 1 : 0, .35);
    _silence += dt;
    if (!MediaQuery.disableAnimationsOf(context)) {
      _time += dt;
      // Rise quickly but not instantly, then fall away.
      _beatTarget *= math.exp(-dt / .26);
      _dropTarget *= math.exp(-dt / .9);
      final breath = .2 + .14 * math.sin(_time * 1.3);
      final target = _silence > 2 ? breath : math.max(_beatTarget, .06);
      _beat = ease(_beat, target, target > _beat ? .035 : .08);
      _drop = ease(_drop, _dropTarget, _dropTarget > _drop ? .06 : .15);
    } else {
      _beat = .2;
      _drop = 0;
    }
    _first = Color.lerp(_first, widget.colors.$1, 1 - math.exp(-dt / .4))!;
    _second = Color.lerp(_second, widget.colors.$2, 1 - math.exp(-dt / .4))!;
    _frame.tick();
    if (!_on && _presence < .01) {
      _presence = 0;
      _ticker.stop();
    }
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: RepaintBoundary(
      child: CustomPaint(size: Size.infinite, painter: _GlowPainter(this, _shader, _frame)),
    ),
  );
}

class _GlowPainter extends CustomPainter {
  _GlowPainter(this.state, this.shader, Listenable frame) : super(repaint: frame);
  final _GlowState state;
  final ui.FragmentShader? shader;

  @override
  void paint(Canvas canvas, Size size) {
    final s = shader;
    if (s == null || state._presence == 0 || size.isEmpty) return;
    final wide = size.width > size.height;
    var i = 0;
    for (final v in [
      size.width,
      size.height,
      size.width * (wide ? .32 : .48),
      size.height * (wide ? .52 : .4),
      state._presence,
      state._beat,
      state._drop,
      state._time,
      for (final c in [state._first, state._second]) ...[c.r, c.g, c.b],
    ]) {
      s.setFloat(i++, v);
    }
    canvas.drawRect(Offset.zero & size, Paint()..shader = s);
  }

  @override
  bool shouldRepaint(_GlowPainter old) => old.shader != shader;
}
