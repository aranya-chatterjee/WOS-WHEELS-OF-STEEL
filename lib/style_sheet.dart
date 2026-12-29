import 'package:material_ui/material_ui.dart';

import 'deck/deck_style.dart';
import 'style_store.dart';

Future<void> showStyleSheet(BuildContext context, StyleStore store) => showModalBottomSheet(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  barrierColor: Colors.transparent, // Keep the deck visible while choosing.
  builder: (context) => ValueListenableBuilder(
    valueListenable: store,
    builder: (context, s, _) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Deck', style: TextStyle(fontFamily: 'BarlowCondensed', fontSize: 24)),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final f in finishes)
                    _Swatch(f.name, f.plinth, f == s.finish, () => store.choose(finish: f)),
                ],
              ),
            ),
            const SizedBox(height: 12),
            const Text('Vinyl', style: TextStyle(fontFamily: 'BarlowCondensed', fontSize: 24)),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final v in vinyls)
                    _Swatch(v.name, v.color, v == s.vinyl, () => store.choose(vinyl: v)),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  ),
);

class _Swatch extends StatelessWidget {
  const _Swatch(this.name, this.color, this.selected, this.onTap);
  final String name;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ink = Theme.of(context).colorScheme.onSurface;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: SizedBox(
            width: 64,
            child: Column(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: ink.withValues(alpha: selected ? 1 : .35),
                      width: selected ? 3 : 1,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(name, style: const TextStyle(fontSize: 13)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
