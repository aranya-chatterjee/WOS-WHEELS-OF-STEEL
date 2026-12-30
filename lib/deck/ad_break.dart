import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import 'break_art.dart';

/// Takes the record's place while the music app plays an advertisement.
class AdBreak extends StatefulWidget {
  const AdBreak({super.key, required this.accent});
  final Color accent;

  @override
  State<AdBreak> createState() => _AdBreakState();
}

class _AdBreakState extends State<AdBreak> with SingleTickerProviderStateMixin {
  final _time = ValueNotifier(0.0);
  late final Ticker _ticker = createTicker((t) => _time.value = t.inMicroseconds / 1e6);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.disableAnimationsOf(context);
    if (still) _ticker.stop();
    if (!still && !_ticker.isActive) _ticker.start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Coffee break. An advertisement is playing.',
    child: RepaintBoundary(
      child: CustomPaint(
        size: Size.infinite,
        painter: BreakPainter(accent: widget.accent, time: _time),
      ),
    ),
  );
}
