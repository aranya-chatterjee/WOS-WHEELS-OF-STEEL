import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wheels_of_steel/deck/ad_break.dart';
import 'package:wheels_of_steel/music/demo_connection.dart';
import 'package:wheels_of_steel/music/music_connection.dart';
import 'package:wheels_of_steel/music/now_playing.dart';
import 'package:wheels_of_steel/music/player.dart';
import 'package:wheels_of_steel/music/system_connection.dart';
import 'package:wheels_of_steel/shelf.dart';

import 'deck_test.dart' show FakeConnection, pumpDeck, song, start;

const sources = [MusicSource('spotify', 'Spotify'), MusicSource('ytm', 'YouTube Music')];

void main() {
  testWidgets('picking an app starts it, without opening it first', (tester) async {
    final c = await pumpDeck(
      tester,
      const MusicUpdate(ConnectionStatus.connected, null, sources, [], true),
    );
    await tester.ensureVisible(find.text('YouTube Music'));
    await tester.tap(find.text('YouTube Music'));
    await tester.pump();
    expect(c.log, ['select ytm', 'start ytm']);
    expect(find.text('Starting YouTube Music'), findsOneWidget);
    // It never arrives, so say so instead of waiting for ever.
    await tester.pump(const Duration(seconds: 26));
    await tester.pump();
    expect(find.textContaining("YouTube Music didn't start"), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the picker switches app and searches', (tester) async {
    final c = await pumpDeck(
      tester,
      MusicUpdate(ConnectionStatus.connected, song(playing: true), sources, const [], true),
    );
    await tester.tap(find.text('From Spotify'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.enterText(find.byType(EditableText), ' daft punk ');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    expect(c.log, ['search daft punk']);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('says what to do when the music app opens for a search', (tester) async {
    final c = await pumpDeck(
      tester,
      MusicUpdate(ConnectionStatus.connected, song(playing: true), sources, const [], true),
    );
    c.opens = true;
    await tester.tap(find.text('From Spotify'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.enterText(find.byType(EditableText), 'abba');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('then come back here'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('apps that are missing are listed, and lead to the store', (tester) async {
    final c = await pumpDeck(
      tester,
      MusicUpdate(ConnectionStatus.connected, song(playing: true), const [
        MusicSource('ytm', 'YouTube Music'),
        MusicSource('apple', 'Apple Music', installed: false),
      ]),
    );
    await tester.tap(find.text('From Spotify'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Not installed. Tap to get it'), findsOneWidget);
    await tester.tap(find.text('Apple Music'));
    await tester.pump();
    expect(c.log, ['install apple']);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the shelf shows the queue and plays from it', (tester) async {
    final c = await pumpDeck(
      tester,
      MusicUpdate(ConnectionStatus.connected, song(), sources, const [
        ShelfItem(id: '41', title: 'Next one'),
        ShelfItem(id: '42', title: 'After that'),
      ]),
    );
    // The screen stays clear until you ask for the records.
    expect(find.byType(RecordHand), findsNothing);
    await tester.ensureVisible(find.byTooltip('Up next'));
    await tester.tap(find.byTooltip('Up next'));
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    expect(find.text('Up next'), findsOneWidget);
    // Tapping one at the side brings it to the front; tapping again plays it.
    final card = find.descendant(of: find.byType(Stack), matching: find.text('After that'));
    await tester.tap(card.last);
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    expect(c.log, isEmpty);
    await tester.tap(card.last);
    expect(c.log, ['up next 42']);
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    expect(find.byType(RecordHand), findsNothing);
    await tester.tap(find.byTooltip('Up next'));
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    // Flicking the other way stops at the first.
    await tester.fling(find.byType(RecordHand), const Offset(120, 0), 600);
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    await tester.tap(find.descendant(of: find.byType(Stack), matching: find.text('Next one')).last);
    expect(c.log.last, 'up next 41');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('an advertisement brings out the coffee and hides the controls', (tester) async {
    await pumpDeck(
      tester,
      MusicUpdate(
        ConnectionStatus.connected,
        NowPlaying(
          title: 'Advertisement',
          artist: '',
          source: 'Spotify',
          position: Duration.zero,
          duration: const Duration(seconds: 30),
          playing: true,
          updatedAt: start,
          isAd: true,
          canSeek: true,
        ),
      ),
    );
    expect(find.byType(AdBreak), findsOneWidget);
    expect(find.text('Time for a break'), findsOneWidget);
    expect(find.byTooltip('Next track'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  test('played records are remembered, but advertisements are not', () async {
    var now = start;
    final demo = DemoConnection(now: () => now);
    final player = Player(demo: demo, clock: () => now);
    await Future<void>.delayed(Duration.zero);
    await player.play();
    for (var i = 0; i < 3; i++) {
      await player.next();
      await Future<void>.delayed(Duration.zero);
    }
    expect(player.track!.isAd, isTrue);
    expect(player.track!.seekable, isFalse);
    expect(player.recent.map((r) => r.title), ['Moon Jelly', 'Neon Laundry', 'Peach Soda']);
    player.dispose();
  });

  test('the chosen app is passed on at launch, and remembered', () async {
    final c = FakeConnection(const MusicUpdate(ConnectionStatus.connected, null, sources));
    String? saved = 'spotify';
    final player = Player(
      demo: DemoConnection(),
      device: c,
      source: 'spotify',
      onSourceChosen: (s) => saved = s,
    );
    await Future<void>.delayed(Duration.zero);
    expect(player.chosen?.name, 'Spotify');
    await player.choose(null);
    expect(saved, isNull);
    expect(c.log, ['select spotify', 'select null']);
    player.dispose();
  });

  test('sources, queue and ad flag are read from the system', () {
    final u = SystemConnection.parseUpdate({
      'access': true,
      'canSearch': true,
      'sources': [
        {'id': 'a', 'name': 'A'},
      ],
      'upNext': [
        {'id': '1', 'title': 'T'},
      ],
      'track': {'title': 'x', 'ad': true, 'sourceId': 'a'},
    }, start);
    expect(u.sources.single.name, 'A');
    expect(u.upNext.single.source, 'a');
    expect(u.canSearch, isTrue);
    expect(u.nowPlaying!.isAd, isTrue);
  });
}
