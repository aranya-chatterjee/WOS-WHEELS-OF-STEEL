import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'deck/deck_style.dart';
import 'deck/turntable.dart';
import 'format.dart';
import 'music/music_connection.dart';
import 'music/player.dart';
import 'style_sheet.dart';
import 'style_store.dart';

class WheelsOfSteel extends StatelessWidget {
  const WheelsOfSteel({super.key, required this.player, required this.style});
  final Player player;
  final StyleStore style;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: style,
    builder: (context, s, _) {
      final f = s.finish;
      final light = f.plinth.computeLuminance() > .3;
      return MaterialApp(
        title: 'Wheels of Steel',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          fontFamily: 'Barlow',
          scaffoldBackgroundColor: f.plinth,
          colorScheme:
              ColorScheme.fromSeed(
                seedColor: f.accent,
                brightness: light ? Brightness.light : Brightness.dark,
              ).copyWith(
                surface: f.plinth,
                onSurface: f.ink,
                onSurfaceVariant: f.ink,
                surfaceContainerLow: f.plinth,
                primary: f.ink,
                onPrimary: f.plinth,
              ),
        ),
        home: DeckScreen(player: player, style: style),
      );
    },
  );
}

class DeckScreen extends StatefulWidget {
  const DeckScreen({super.key, required this.player, required this.style});
  final Player player;
  final StyleStore style;

  @override
  State<DeckScreen> createState() => _DeckScreenState();
}

class _DeckScreenState extends State<DeckScreen> {
  final _preview = ValueNotifier<Duration?>(null);

  @override
  void initState() {
    super.initState();
    widget.player.addListener(_showProblem);
  }

  @override
  void dispose() {
    widget.player.removeListener(_showProblem);
    _preview.dispose();
    super.dispose();
  }

  void _showProblem() {
    final p = widget.player.takeProblem();
    if (p != null) _say(p);
  }

  void _say(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  @override
  Widget build(BuildContext context) {
    final deck = Turntable(
      player: widget.player,
      style: widget.style.value,
      preview: _preview,
      onRefused: _say,
    );
    final panel = ListenableBuilder(
      listenable: widget.player,
      builder: (context, _) => _Panel(player: widget.player, preview: _preview),
    );
    return Scaffold(
      body: CustomPaint(
        painter: _Plinth(widget.style.value.finish),
        child: SafeArea(
          child: Column(
            children: [
              _TopBar(player: widget.player, onStyle: () => showStyleSheet(context, widget.style)),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, box) {
                    if (box.maxWidth > box.maxHeight * 1.15) {
                      return Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: Padding(padding: const EdgeInsets.all(12), child: deck),
                          ),
                          Expanded(
                            flex: 2,
                            child: Center(
                              child: SingleChildScrollView(
                                padding: const EdgeInsets.fromLTRB(8, 8, 28, 8),
                                child: panel,
                              ),
                            ),
                          ),
                        ],
                      );
                    }
                    return Column(
                      children: [
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: deck,
                          ),
                        ),
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxHeight: box.maxHeight * .55,
                            maxWidth: 520,
                          ),
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(24, 4, 24, 20),
                            child: panel,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Fine brushed lines, so the whole screen reads as the deck's top plate.
class _Plinth extends CustomPainter {
  _Plinth(this.finish);
  final DeckFinish finish;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..strokeWidth = 1;
    var seed = 7;
    for (var y = 0.0; y < size.height; y += 2) {
      seed = (seed * 1103515245 + 12345) & 0x7fffffff;
      p.color = (seed & 0x1000 == 0 ? Colors.white : Colors.black).withValues(
        alpha: (seed >> 16 & 15) / 15 * .05,
      );
      canvas.drawLine(Offset(0, y), Offset(size.width, y), p);
    }
  }

  @override
  bool shouldRepaint(_Plinth old) => old.finish != finish;
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.player, required this.onStyle});
  final Player player;
  final VoidCallback onStyle;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 8, 12, 0),
    child: Row(
      children: [
        Expanded(
          child: ListenableBuilder(
            listenable: player,
            builder: (context, _) {
              final source = player.track?.source ?? '';
              return Text(
                player.isDemo
                    ? 'Demo'
                    : source.isEmpty
                    ? 'Wheels of Steel'
                    : 'From $source',
                style: const TextStyle(fontSize: 16),
                overflow: TextOverflow.ellipsis,
              );
            },
          ),
        ),
        IconButton(
          onPressed: onStyle,
          tooltip: 'Change your deck',
          icon: const Icon(Icons.palette_outlined),
        ),
      ],
    ),
  );
}

const _headline = TextStyle(fontFamily: 'BarlowCondensed', fontSize: 34, height: 1.05);
const _body = TextStyle(fontSize: 16, height: 1.4);

class _Panel extends StatelessWidget {
  const _Panel({required this.player, required this.preview});
  final Player player;
  final ValueNotifier<Duration?> preview;

  @override
  Widget build(BuildContext context) {
    if (!player.isDemo && player.status == ConnectionStatus.needsAccess) return _access();
    final t = player.track;
    if (t == null) return _empty();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          t.title.isEmpty ? 'Untitled track' : t.title,
          style: _headline,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 4),
        Text(t.artist, style: _body, maxLines: 1, overflow: TextOverflow.ellipsis),
        const SizedBox(height: 12),
        _Time(player: player, preview: preview),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              iconSize: 34,
              tooltip: 'Previous track',
              onPressed: t.canSkipPrevious ? player.previous : null,
              icon: const Icon(Icons.skip_previous),
            ),
            const SizedBox(width: 20),
            IconButton.filled(
              iconSize: 40,
              padding: const EdgeInsets.all(14),
              tooltip: t.playing ? 'Pause' : 'Play',
              onPressed: t.playing ? player.pause : player.play,
              icon: Icon(t.playing ? Icons.pause : Icons.play_arrow),
            ),
            const SizedBox(width: 20),
            IconButton(
              iconSize: 34,
              tooltip: 'Next track',
              onPressed: t.canSkipNext ? player.next : null,
              icon: const Icon(Icons.skip_next),
            ),
          ],
        ),
        if (player.isDemo) ...[
          const SizedBox(height: 12),
          if (player.status == ConnectionStatus.unsupported)
            const Text("This version can't connect to music on this device yet.", style: _body)
          else
            Center(
              child: TextButton(onPressed: player.useDevice, child: const Text('Leave demo')),
            ),
        ],
      ],
    );
  }

  Widget _access() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text('Connect your music', style: _headline),
      const SizedBox(height: 8),
      const Text(
        'Works with Spotify, Apple Music, YouTube Music and most other players. '
        'Android calls this "notification access", but Wheels of Steel only uses it '
        'to see and control what\'s playing. It never reads your notifications.',
        style: _body,
      ),
      const SizedBox(height: 16),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          FilledButton(onPressed: player.connect, child: const Text('Allow access')),
          TextButton(onPressed: player.useDemo, child: const Text('Try the demo')),
        ],
      ),
    ],
  );

  Widget _empty() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text('Nothing playing', style: _headline),
      const SizedBox(height: 8),
      const Text('Start a song in your music app and it will land on the deck.', style: _body),
      const SizedBox(height: 12),
      TextButton(onPressed: player.useDemo, child: const Text('Try the demo')),
    ],
  );
}

class _Time extends StatefulWidget {
  const _Time({required this.player, required this.preview});
  final Player player;
  final ValueNotifier<Duration?> preview;

  @override
  State<_Time> createState() => _TimeState();
}

class _TimeState extends State<_Time> {
  late final Timer _timer = Timer.periodic(
    const Duration(milliseconds: 500),
    (_) => setState(() {}),
  );

  @override
  void initState() {
    super.initState();
    _timer;
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: widget.preview,
    builder: (context, scrub, _) {
      final total = widget.player.track?.duration ?? Duration.zero;
      final now = clock(scrub ?? widget.player.position);
      return Text(
        total == Duration.zero ? now : '$now / ${clock(total)}',
        style: const TextStyle(fontSize: 16, fontFeatures: [FontFeature.tabularFigures()]),
      );
    },
  );
}
