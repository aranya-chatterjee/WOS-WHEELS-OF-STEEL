import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'deck/ad_break.dart';
import 'deck/cover_finish.dart';
import 'deck/deck_style.dart';
import 'deck/plinth_painter.dart';
import 'deck/turntable.dart';
import 'extension_sheet.dart';
import 'format.dart';
import 'glow/beat_feed.dart';
import 'glow/choose_glow.dart';
import 'glow/glow.dart';
import 'music/music_connection.dart';
import 'music/now_playing.dart';
import 'music/player.dart';
import 'shelf.dart';
import 'source_sheet.dart';
import 'style_sheet.dart';
import 'style_store.dart';

class WheelsOfSteel extends StatefulWidget {
  const WheelsOfSteel({super.key, required this.player, required this.style, this.beats});
  final Player player;
  final StyleStore style;

  /// Null where the app can't hear what the device is playing.
  final SystemBeats? beats;

  @override
  State<WheelsOfSteel> createState() => _WheelsOfSteelState();
}

class _WheelsOfSteelState extends State<WheelsOfSteel> {
  late final _cover = CoverFinish(widget.player);

  @override
  void dispose() {
    _cover.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.style, _cover]),
    builder: (context, _) {
      final chosen = widget.style.value;
      final mood = chosen.finish.id == coverFinish.id ? _cover.value : null;
      final f = mood?.finish ?? chosen.finish;
      return MaterialApp(
        title: 'Wheels of Steel',
        debugShowCheckedModeBanner: false,
        themeAnimationDuration: const Duration(milliseconds: 500),
        theme: ThemeData(
          fontFamily: 'Barlow',
          scaffoldBackgroundColor: f.plinth,
          colorScheme:
              ColorScheme.fromSeed(
                seedColor: f.accent,
                brightness: f.ink.computeLuminance() < .5 ? Brightness.light : Brightness.dark,
              ).copyWith(
                surface: f.plinth,
                surfaceContainerLow: f.plinth,
                onSurface: f.ink,
                onSurfaceVariant: f.ink,
                primary: f.ink,
                onPrimary: f.plinth,
              ),
        ),
        home: DeckScreen(
          player: widget.player,
          store: widget.style,
          style: chosen.copyWith(finish: f),
          ambience: mood?.glow,
          beats: widget.beats,
        ),
      );
    },
  );
}

class DeckScreen extends StatefulWidget {
  const DeckScreen({
    super.key,
    required this.player,
    required this.store,
    required this.style,
    this.ambience,
    this.beats,
  });
  final Player player;
  final StyleStore store;

  /// What to draw, with any cover colours already applied.
  final DeckStyle style;

  /// Blurred cover for the background, when the deck matches the cover.
  final ui.Image? ambience;
  final SystemBeats? beats;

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
    final turntable = Turntable(
      player: widget.player,
      style: widget.style,
      preview: _preview,
      onRefused: _say,
    );
    // The deck stays put underneath, so the record is still there after the ad.
    final deck = ListenableBuilder(
      listenable: widget.player,
      builder: (context, _) {
        final ad = widget.player.track?.isAd ?? false;
        final fade = MediaQuery.disableAnimationsOf(context) ? 0 : 450;
        return Stack(
          fit: StackFit.expand,
          children: [
            IgnorePointer(
              ignoring: ad,
              child: AnimatedOpacity(
                opacity: ad ? 0 : 1,
                duration: Duration(milliseconds: fade),
                child: turntable,
              ),
            ),
            AnimatedSwitcher(
              duration: Duration(milliseconds: fade),
              transitionBuilder: (child, a) => FadeTransition(
                opacity: a,
                child: SlideTransition(
                  position: Tween(
                    begin: const Offset(0, .25),
                    end: Offset.zero,
                  ).animate(CurvedAnimation(parent: a, curve: Curves.easeOutBack)),
                  child: child,
                ),
              ),
              child: ad ? AdBreak(accent: widget.style.finish.accent) : const SizedBox.shrink(),
            ),
          ],
        );
      },
    );
    final panel = ListenableBuilder(
      listenable: widget.player,
      builder: (context, _) => _Panel(
        player: widget.player,
        preview: _preview,
        // Offered once, on devices that have to ask before hearing the music.
        onOfferBeat: (widget.beats?.asksFirst ?? false) && !widget.store.glowChosen
            ? () => chooseGlow(context, widget.store, widget.beats, GlowMode.beat)
            : null,
      ),
    );
    final finish = widget.style.finish;
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 900),
            layoutBuilder: (current, previous) =>
                Stack(fit: StackFit.expand, children: [...previous, ?current]),
            child: RepaintBoundary(
              key: ValueKey(widget.ambience ?? widget.style.finish.id),
              child: CustomPaint(
                painter: PlinthPainter(finish.plinth, finish.pattern, ambience: widget.ambience),
              ),
            ),
          ),
          Glow(
            player: widget.player,
            mode: widget.style.glow,
            colors: finish.light,
            deviceBeats: widget.beats,
          ),
          SafeArea(
            child: Column(
              children: [
                _TopBar(
                  player: widget.player,
                  onStyle: () => showStyleSheet(context, widget.store, widget.beats),
                ),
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
        ],
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.player, required this.onStyle});
  final Player player;
  final VoidCallback onStyle;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
    child: Row(
      children: [
        Expanded(
          child: ListenableBuilder(
            listenable: player,
            builder: (context, _) {
              final source = player.track?.source ?? '';
              final label = player.isDemo
                  ? 'Demo'
                  : player.starting != null
                  ? 'Starting ${player.starting!.name}...'
                  : source.isNotEmpty
                  ? 'From $source'
                  : player.chosen?.name ?? 'Wheels of Steel';
              const style = TextStyle(fontSize: 16);
              if (player.isDemo || player.sources.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.only(left: 12),
                  child: Text(label, style: style, overflow: TextOverflow.ellipsis),
                );
              }
              return Align(
                alignment: Alignment.centerLeft,
                child: Tooltip(
                  message: 'Choose where to play from',
                  child: TextButton(
                    onPressed: () => showSourceSheet(context, player),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(label, style: style, overflow: TextOverflow.ellipsis),
                        ),
                        const Icon(Icons.expand_more),
                      ],
                    ),
                  ),
                ),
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

const _headline = TextStyle(fontFamily: 'BagelFatOne', fontSize: 38, height: 1.05);
const _body = TextStyle(fontSize: 16, height: 1.4);

class _Panel extends StatelessWidget {
  const _Panel({required this.player, required this.preview, this.onOfferBeat});
  final VoidCallback? onOfferBeat;
  final Player player;
  final ValueNotifier<Duration?> preview;

  @override
  Widget build(BuildContext context) {
    if (!player.isDemo && player.status == ConnectionStatus.needsAccess) return _access();
    final t = player.track;
    if (t == null) return _empty(context);
    if (t.isAd) return _ad(t);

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
        Row(
          children: [
            Expanded(
              child: _Time(player: player, preview: preview),
            ),
            if (shelfOf(player).$2.isNotEmpty)
              IconButton(
                onPressed: () => showRecords(context, player),
                tooltip: shelfOf(player).$1,
                icon: Icon(player.upNext.isEmpty ? Icons.history : Icons.queue_music, size: 28),
              ),
          ],
        ),
        const SizedBox(height: 4),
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
        if (!player.isDemo && onOfferBeat != null)
          Center(
            child: TextButton(onPressed: onOfferBeat, child: const Text('Glow with the beat')),
          ),
        if (player.offerExtension)
          Center(
            child: TextButton(
              onPressed: () => showExtensionSheet(context, player),
              child: const Text('Using YouTube Music? See what plays next'),
            ),
          ),
        if (player.isDemo) ...[
          const SizedBox(height: 12),
          if (player.status == ConnectionStatus.unsupported)
            const Text(
              kIsWeb
                  ? 'Turn the record, move the needle, or swipe the label.'
                  : "This version can't connect to music on this device yet.",
              style: _body,
            )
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
      Text(
        defaultTargetPlatform == TargetPlatform.macOS
            ? 'Your Mac will ask if Wheels of Steel can control Spotify or Music. It only uses '
                  'that to show the song and to play, pause and skip. If you said no before, '
                  'you can switch it on in the Settings page that opens.'
            : 'Works with Spotify, Apple Music, YouTube Music and most other players. '
                  'Android calls this "notification access", but Wheels of Steel only uses it '
                  "to see and control what's playing. It never reads your notifications.",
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

  Widget _ad(NowPlaying t) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text('Time for a break', style: _headline),
      const SizedBox(height: 8),
      Text(
        '${t.source.isEmpty ? 'Your music app' : t.source} is playing an advertisement. '
        'Your record will be back in a moment.',
        style: _body,
      ),
      const SizedBox(height: 12),
      _Time(player: player, preview: preview),
    ],
  );

  Widget _empty(BuildContext context) {
    final starting = player.starting, sources = player.sources;
    if (starting != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Starting ${starting.name}', style: _headline),
          const SizedBox(height: 8),
          const Text('If the app opens, come back here once your music is playing.', style: _body),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(sources.isEmpty ? 'Nothing playing' : 'Pick your music', style: _headline),
        const SizedBox(height: 8),
        Text(
          sources.isEmpty
              ? 'Start a song in your music app and it will land on the deck.'
              : 'Choose an app and it picks up where you left off.',
          style: _body,
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final s in sources.where((s) => s.installed).take(5))
              FilledButton(onPressed: () => player.choose(s), child: Text(s.name)),
            if (player.canSearch)
              IconButton.outlined(
                onPressed: () => showSourceSheet(context, player),
                tooltip: 'Play a song, artist or album',
                icon: const Icon(Icons.search),
              ),
            TextButton(onPressed: player.useDemo, child: const Text('Try the demo')),
          ],
        ),
      ],
    );
  }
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
