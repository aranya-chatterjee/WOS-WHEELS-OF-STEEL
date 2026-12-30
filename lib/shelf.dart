import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'music/music_connection.dart';
import 'music/player.dart';

/// Records to flick through: what plays next, or what played earlier when the
/// music app keeps its queue to itself.
(String, List<ShelfItem>) shelfOf(Player player) =>
    player.upNext.isNotEmpty ? ('Up next', player.upNext) : ('Played earlier', player.recent);

/// Fans the records out over the deck, like a hand of cards.
Future<void> showRecords(BuildContext context, Player player) => showGeneralDialog(
  context: context,
  barrierDismissible: true,
  barrierLabel: 'Close the records',
  barrierColor: const Color(0xB3100C14),
  transitionDuration: const Duration(milliseconds: 220),
  transitionBuilder: (context, a, _, child) => FadeTransition(opacity: a, child: child),
  pageBuilder: (context, _, _) => _RecordsPage(player: player),
);

class _RecordsPage extends StatelessWidget {
  const _RecordsPage({required this.player});
  final Player player;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: player,
    builder: (context, _) {
      final (label, items) = shelfOf(player);
      final coming = player.upNext.isNotEmpty;
      final locked = player.track?.isAd ?? false;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => Navigator.pop(context),
        onVerticalDragEnd: (d) {
          if ((d.primaryVelocity ?? 0) > 300) Navigator.pop(context);
        },
        child: Material(
          type: MaterialType.transparency,
          child: SafeArea(
            child: Align(
              alignment: const Alignment(0, .8),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: DefaultTextStyle.merge(
                  style: const TextStyle(color: Color(0xFFFFFBF2)),
                  child: items.isEmpty
                      ? const Text('No records yet', style: TextStyle(fontSize: 18))
                      : RecordHand(
                          items: items,
                          label: label,
                          onPlay: locked
                              ? null
                              : (item) {
                                  coming ? player.playUpNext(item) : player.playAgain(item);
                                  Navigator.pop(context);
                                },
                        ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

/// A fan of sleeves. Drag, flick or scroll to go through them; the one in focus
/// rises out of the hand, and tapping it plays it.
class RecordHand extends StatefulWidget {
  const RecordHand({super.key, required this.items, required this.label, required this.onPlay});
  final List<ShelfItem> items;
  final String label;
  final ValueChanged<ShelfItem>? onPlay;

  static const height = 330.0;

  @override
  State<RecordHand> createState() => _RecordHandState();
}

class _RecordHandState extends State<RecordHand> with TickerProviderStateMixin {
  static const _card = 148.0, _radius = 900.0, _step = 5 * math.pi / 180;

  /// Pixels of drag that move the hand on by one record.
  static const _perCard = 84.0;

  /// Which record is in focus; fractions are on the way between two.
  late final _at = AnimationController.unbounded(vsync: this)..addListener(_tick);

  /// 0 is a closed stack, 1 a fully opened hand.
  late final _open = AnimationController(vsync: this, duration: const Duration(milliseconds: 750));
  int _felt = 0;

  int get _last => widget.items.length - 1;
  int get _focus => _at.value.round().clamp(0, _last);
  bool get _still => MediaQuery.disableAnimationsOf(context);

  static String _names(List<ShelfItem> items) =>
      [for (final i in items) '${i.id} ${i.title}'].join('\n');

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_open.isDismissed) _still ? _open.value = 1 : _open.forward();
  }

  @override
  void didUpdateWidget(RecordHand old) {
    super.didUpdateWidget(old);
    // Covers arriving late don't count as a new hand.
    if (_names(old.items) == _names(widget.items)) return;
    _felt = 0;
    _at.value = 0;
    if (!_still) _open.forward(from: .25);
  }

  @override
  void dispose() {
    _at.dispose();
    _open.dispose();
    super.dispose();
  }

  void _tick() {
    if (_focus == _felt) return;
    setState(() => _felt = _focus);
    HapticFeedback.selectionClick();
  }

  void _goTo(int i) {
    final to = i.clamp(0, _last).toDouble();
    if (_still) {
      _at.value = to;
    } else {
      _at.animateTo(to, duration: const Duration(milliseconds: 380), curve: Curves.easeOutBack);
    }
  }

  void _drag(DragUpdateDetails d) {
    final past = _at.value < 0 || _at.value > _last;
    // Stretches a little at either end.
    _at.value = (_at.value - d.delta.dx / _perCard * (past ? .35 : 1)).clamp(-.6, _last + .6);
  }

  void _release(DragEndDetails d) =>
      _goTo((_at.value - d.velocity.pixelsPerSecond.dx / _perCard * .16).round());

  void _wheel(PointerSignalEvent e) {
    if (e is! PointerScrollEvent) return;
    GestureBinding.instance.pointerSignalResolver.register(e, (_) {
      final by = e.scrollDelta.dx.abs() > e.scrollDelta.dy.abs()
          ? e.scrollDelta.dx
          : e.scrollDelta.dy;
      if (by != 0) _goTo(_focus + by.sign.toInt());
    });
  }

  void _tap(int i) {
    if (i != _focus) return _goTo(i);
    final item = widget.items[i];
    if (item.id.isNotEmpty) widget.onPlay?.call(item);
  }

  @override
  Widget build(BuildContext context) {
    final focused = widget.items[_felt.clamp(0, _last)];
    return SizedBox(
      height: RecordHand.height,
      child: Listener(
        onPointerSignal: _wheel,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: (_) => _at.stop(),
          onHorizontalDragUpdate: _drag,
          onHorizontalDragEnd: _release,
          onHorizontalDragCancel: () => _goTo(_focus),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: ExcludeSemantics(
                  child: Column(
                    children: [
                      Text(widget.label, style: const TextStyle(fontSize: 16)),
                      const SizedBox(height: 2),
                      Text(
                        focused.title,
                        style: const TextStyle(
                          fontFamily: 'BagelFatOne',
                          fontSize: 28,
                          height: 1.1,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        focused.artist,
                        style: const TextStyle(fontSize: 15),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, box) => AnimatedBuilder(
                    animation: Listenable.merge([_at, _open]),
                    builder: (context, _) => _fan(box.maxWidth),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _fan(double width) {
    final at = _at.value, open = Curves.easeOutBack.transform(_open.value);
    // The focus slides across as you go, so the hand always fills the space.
    final along = _last == 0 ? .5 : (at / _last).clamp(0.0, 1.0);
    final side = math.min(.5, 116 / width);
    final focusX = width * (_last == 0 ? .5 : side + (1 - 2 * side) * along);
    final visible = [
      for (var i = 0; i <= _last; i++)
        if ((i - at).abs() * _radius * _step < width + _card) i,
    ]..sort((a, b) => (b - at).abs().compareTo((a - at).abs())); // Nearest on top.

    return Stack(
      clipBehavior: Clip.none,
      children: [for (final i in visible) _placed(i, at, open, focusX)],
    );
  }

  Widget _placed(int i, double at, double open, double focusX) {
    final rel = i - at, near = 1 - rel.abs().clamp(0.0, 1.0);
    final lift = Curves.easeOut.transform(near) * open.clamp(0.0, 1.0);
    final angle = rel * _step * open;
    // Neighbours make room for the record in focus.
    final room = rel.clamp(-1.0, 1.0) * 26 * open;
    final x = focusX + math.sin(angle) * _radius + room;
    final y = (1 - math.cos(angle)) * _radius - lift * 24 + 46;
    return Positioned(
      key: ValueKey(i),
      left: x - _card / 2,
      top: y,
      width: _card,
      height: _card,
      child: Transform.rotate(
        angle: angle,
        child: Transform.scale(
          scale: 1 + lift * .1,
          child: _Sleeve(
            item: widget.items[i],
            onTap: () => _tap(i),
            onActivate: widget.items[i].id.isEmpty || widget.onPlay == null
                ? null
                : () => widget.onPlay!(widget.items[i]),
          ),
        ),
      ),
    );
  }
}

class _Sleeve extends StatelessWidget {
  const _Sleeve({required this.item, required this.onTap, required this.onActivate});
  final ShelfItem item;
  final VoidCallback onTap;

  /// Plays at once, for screen readers, where there is no focus to see.
  final VoidCallback? onActivate;

  /// Plain sleeves for records whose cover we don't have, told apart by title.
  static const _plain = [
    Color(0xFFFF6FB0),
    Color(0xFF2B47FF),
    Color(0xFFB8F23A),
    Color(0xFFFF7A2F),
    Color(0xFF17B8A6),
    Color(0xFFFFD02E),
  ];

  @override
  Widget build(BuildContext context) {
    final art = item.art;
    final color = _plain[item.title.codeUnits.fold(0, (a, b) => a + b) % _plain.length];
    return Semantics(
      button: onActivate != null,
      label: item.artist.isEmpty ? item.title : '${item.title} by ${item.artist}',
      excludeSemantics: true,
      onTap: onActivate,
      child: GestureDetector(
        onTap: onTap,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(5),
            boxShadow: const [
              BoxShadow(color: Color(0x66000000), blurRadius: 9, offset: Offset(-2, 3)),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: Stack(
              fit: StackFit.expand,
              children: [
                art != null
                    ? Image.memory(
                        art,
                        fit: BoxFit.cover,
                        cacheWidth: 480,
                        gaplessPlayback: true,
                        errorBuilder: (_, _, _) => _title(color),
                      )
                    : _title(color),
                IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(color: const Color(0x66FFFFFF)),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _title(Color color) => Padding(
    padding: const EdgeInsets.all(8),
    child: Text(
      item.title,
      maxLines: 4,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: 13,
        height: 1.15,
        color: color.computeLuminance() > .2 ? const Color(0xFF161218) : const Color(0xFFFFFBF2),
      ),
    ),
  );
}
