import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wheels_of_steel/music/browser_feed.dart';
import 'package:wheels_of_steel/music/combined_connection.dart';
import 'package:wheels_of_steel/music/music_connection.dart';
import 'package:wheels_of_steel/music/now_playing.dart';

import 'deck_test.dart' show FakeConnection, pumpDeck, start;

class FakeBrowser implements BrowserFeed {
  final out = StreamController<MusicUpdate?>.broadcast();
  final log = <String>[];
  @override
  Stream<MusicUpdate?> get updates => out.stream;
  @override
  void send(String command, [Object? value]) => log.add('$command $value');
}

NowPlaying track(String title, String source, {bool playing = true}) => NowPlaying(
  title: title,
  artist: '',
  sourceId: source,
  position: Duration.zero,
  duration: const Duration(minutes: 3),
  playing: playing,
  updatedAt: start,
);

MusicUpdate web({bool playing = true}) => MusicUpdate(
  ConnectionStatus.connected,
  track('From the browser', youtubeSource, playing: playing),
  const [],
  const [ShelfItem(id: '7', title: 'Coming up')],
);

Future<(CombinedConnection, FakeConnection, FakeBrowser, List<MusicUpdate>)> combine(
  MusicUpdate system,
) async {
  final s = FakeConnection(system), b = FakeBrowser(), seen = <MusicUpdate>[];
  final c = CombinedConnection(s, b);
  c.updates.listen(seen.add);
  await Future<void>.delayed(Duration.zero);
  return (c, s, b, seen);
}

void main() {
  test('the extension takes over for YouTube Music, with its queue', () async {
    final (c, s, b, seen) = await combine(
      MusicUpdate(ConnectionStatus.connected, track('A browser tab', youtubeSource)),
    );
    expect(seen.last.offerExtension, isTrue);
    b.out.add(web());
    await Future<void>.delayed(Duration.zero);
    expect(seen.last.nowPlaying!.title, 'From the browser');
    expect(seen.last.upNext.single.title, 'Coming up');
    expect(seen.last.offerExtension, isFalse);
    await c.playUpNext(seen.last.upNext.single);
    await c.seek(const Duration(milliseconds: 1500));
    expect(b.log, ['playUpNext 7', 'seek 1.5']);
    expect(s.log, isEmpty);
    // The tab closes, so go back to what the system says.
    b.out.add(null);
    await Future<void>.delayed(Duration.zero);
    expect(seen.last.nowPlaying!.title, 'A browser tab');
    await c.pause();
    expect(s.log, ['pause']);
  });

  test('another app that is playing keeps the deck', () async {
    final (c, s, b, seen) = await combine(
      MusicUpdate(ConnectionStatus.connected, track('On Spotify', 'spotify')),
    );
    b.out.add(web());
    await Future<void>.delayed(Duration.zero);
    expect(seen.last.nowPlaying!.title, 'On Spotify');
    expect(seen.last.offerExtension, isFalse);
    await c.next();
    expect(s.log, ['next']);
    // Until YouTube Music is picked by hand.
    await c.select(youtubeSource);
    await Future<void>.delayed(Duration.zero);
    expect(seen.last.nowPlaying!.title, 'From the browser');
    await c.start(youtubeSource);
    expect(b.log, ['play null']);
  });

  test('YouTube Music is offered even where the system lacks it', () async {
    final (_, _, _, seen) = await combine(const MusicUpdate(ConnectionStatus.needsAccess));
    expect(seen.last.sources.single.id, youtubeSource);
    expect(seen.last.status, ConnectionStatus.needsAccess);
  });

  testWidgets('the extension is offered next to the music, not in the way', (tester) async {
    await pumpDeck(
      tester,
      MusicUpdate(
        ConnectionStatus.connected,
        track('Song', youtubeSource),
        const [],
        const [],
        false,
        true,
      ),
    );
    final offer = find.text('Using YouTube Music? See what plays next');
    await tester.ensureVisible(offer);
    await tester.tap(offer);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Save the extension'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
