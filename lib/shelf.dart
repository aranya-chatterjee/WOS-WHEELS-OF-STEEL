import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'music/music_connection.dart';
import 'music/player.dart';

/// Records standing on a shelf: what plays next, or what played before when the
/// music app keeps its queue to itself.
class RecordShelf extends StatelessWidget {
  const RecordShelf({super.key, required this.player});
  final Player player;

  static const height = 128.0;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: player,
    builder: (context, _) {
      final next = player.upNext, coming = next.isNotEmpty;
      final items = coming ? next : player.recent;
      if (items.isEmpty) return const SizedBox.shrink();
      final ink = Theme.of(context).colorScheme.onSurface;
      final locked = player.track?.isAd ?? false;
      return SizedBox(
        height: height,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(
                coming ? 'Up next' : 'Played earlier',
                style: const TextStyle(fontFamily: 'BagelFatOne', fontSize: 18),
              ),
            ),
            Expanded(
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                itemCount: items.length,
                itemBuilder: (context, i) => _Sleeve(
                  item: items[i],
                  lean: math.sin(i * 2.4 + 1) * .035,
                  onTap: locked || items[i].id.isEmpty
                      ? null
                      : () => coming ? player.playUpNext(items[i]) : player.playAgain(items[i]),
                ),
              ),
            ),
            // The shelf itself.
            Container(
              height: 9,
              margin: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: Color.lerp(Theme.of(context).colorScheme.surface, ink, .55),
                borderRadius: BorderRadius.circular(3),
                boxShadow: const [
                  BoxShadow(color: Color(0x44000000), blurRadius: 8, offset: Offset(0, 5)),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _Sleeve extends StatelessWidget {
  const _Sleeve({required this.item, required this.lean, required this.onTap});
  final ShelfItem item;
  final double lean;
  final VoidCallback? onTap;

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
    final about = item.artist.isEmpty ? item.title : '${item.title} by ${item.artist}';
    return Tooltip(
      message: about,
      child: Semantics(
        button: onTap != null,
        label: about,
        excludeSemantics: true,
        onTap: onTap,
        child: GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: Padding(
            padding: const EdgeInsets.only(left: 4, right: 10, top: 6),
            child: Align(
              alignment: Alignment.bottomCenter,
              child: Transform.rotate(
                angle: lean,
                alignment: Alignment.bottomCenter,
                child: Container(
                  width: 80,
                  height: 80,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(3),
                    border: Border.all(color: const Color(0x55FFFFFF)),
                    boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 5)],
                  ),
                  child: art != null
                      ? Image.memory(
                          art,
                          fit: BoxFit.cover,
                          cacheWidth: 240,
                          gaplessPlayback: true,
                          errorBuilder: (_, _, _) => _title(color),
                        )
                      : _title(color),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _title(Color color) => Padding(
    padding: const EdgeInsets.all(6),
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
