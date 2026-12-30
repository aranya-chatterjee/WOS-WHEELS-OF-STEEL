import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wheels_of_steel/app.dart';
import 'package:wheels_of_steel/deck/deck_geometry.dart';
import 'package:wheels_of_steel/deck/deck_style.dart';
import 'package:wheels_of_steel/deck/turntable.dart';
import 'package:wheels_of_steel/format.dart';
import 'package:wheels_of_steel/music/system_connection.dart';
import 'package:wheels_of_steel/music/demo_connection.dart';
import 'package:wheels_of_steel/music/music_connection.dart';
import 'package:wheels_of_steel/music/now_playing.dart';
import 'package:wheels_of_steel/music/player.dart';
import 'package:wheels_of_steel/style_store.dart';

class FakeConnection implements MusicConnection {
  FakeConnection(this.first);
  final MusicUpdate first;
  final log = <String>[];
  bool broken = false;

  Future<void> _do(String what) async {
    log.add(what);
    if (broken) throw PlatformException(code: 'gone');
  }

  @override
  Stream<MusicUpdate> get updates => Stream.value(first);
  @override
  Future<void> requestAccess() => _do('access');
  @override
  Future<void> play() => _do('play');
  @override
  Future<void> pause() => _do('pause');
  @override
  Future<void> next() => _do('next');
  @override
  Future<void> previous() => _do('previous');
  @override
  Future<void> seek(Duration p) => _do('seek ${p.inSeconds}');
  @override
  Future<void> select(String? s) => _do('select $s');
  @override
  Future<void> start(String s) => _do('start $s');
  @override
  Future<void> playUpNext(ShelfItem i) => _do('up next ${i.id}');
  @override
  Future<bool> playAgain(ShelfItem i) async {
    await _do('again ${i.title}');
    return opens;
  }

  @override
  Future<bool> search(String w) async {
    await _do('search $w');
    return opens;
  }

  /// Whether searching brings up the music app.
  bool opens = false;
  @override
  Future<void> install(String s) => _do('install $s');
  @override
  Future<String?> report() async => 'Android';
}

final start = DateTime(2026);

NowPlaying song({bool playing = false, bool canSeek = true, bool skip = true}) => NowPlaying(
  title: 'Song',
  artist: 'Artist',
  source: 'Spotify',
  position: const Duration(seconds: 60),
  duration: const Duration(seconds: 200),
  playing: playing,
  updatedAt: start,
  canSeek: canSeek,
  canSkipNext: skip,
  canSkipPrevious: skip,
);

Future<FakeConnection> pumpDeck(
  WidgetTester tester,
  MusicUpdate update, {
  Size size = const Size(400, 800),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final c = FakeConnection(update);
  final player = Player(
    demo: DemoConnection(now: () => start),
    device: c,
    clock: () => start,
  );
  await tester.pumpWidget(
    WheelsOfSteel(player: player, style: StyleStore(await SharedPreferences.getInstance())),
  );
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  return c;
}

(Offset, DeckGeometry) deck(WidgetTester tester) {
  final f = find.byType(Turntable);
  return (tester.getTopLeft(f), DeckGeometry(tester.getSize(f)));
}

Future<void> dragVia(WidgetTester tester, List<Offset> points) async {
  final g = await tester.startGesture(points.first);
  for (final p in points.skip(1)) {
    await g.moveTo(p);
    await tester.pump(const Duration(milliseconds: 16));
  }
  await g.up();
  await tester.pump();
}

void main() {
  test('position advances only while playing and stops at the end', () {
    final later = start.add(const Duration(seconds: 30));
    expect(song().positionAt(later).inSeconds, 60);
    expect(song(playing: true).positionAt(later).inSeconds, 90);
    expect(song(playing: true).positionAt(start.add(const Duration(hours: 1))).inSeconds, 200);
  });

  test('needle position and song progress convert both ways', () {
    for (final size in const [Size(400, 420), Size(900, 500), Size(200, 700)]) {
      final g = DeckGeometry(size);
      for (final p in [0.0, .25, .5, 1.0]) {
        expect(g.progressForAngle(g.angleForProgress(p)), closeTo(p, 1e-6));
      }
      expect(g.progressForAngle(g.restAngle), isNull);
    }
  });

  test('system updates are read, including missing fields', () {
    expect(
      SystemConnection.parseUpdate({'access': false}, start).status,
      ConnectionStatus.needsAccess,
    );
    expect(SystemConnection.parseUpdate({'access': true}, start).nowPlaying, isNull);
    final t = SystemConnection.parseUpdate({
      'access': true,
      'track': {'title': 'A', 'position': 1500, 'duration': -1, 'playing': true},
    }, start).nowPlaying!;
    expect(t.position.inMilliseconds, 1500);
    expect(t.duration, Duration.zero);
    expect(t.seekable, isFalse);
  });

  test('clock and saved styles', () {
    expect(clock(const Duration(seconds: 83)), '1:23');
    expect(clock(const Duration(seconds: 3723)), '1:02:03');
    expect(DeckStyle.fromIds('gone', null).finish.id, 'cover');
  });

  test('a failed command rolls back and reports it', () async {
    final c = FakeConnection(MusicUpdate(ConnectionStatus.connected, song()))..broken = true;
    final p = Player(demo: DemoConnection(), device: c, clock: () => start);
    await Future<void>.delayed(Duration.zero);
    await p.play();
    expect(p.track!.playing, isFalse);
    expect(p.takeProblem(), isNotNull);
    expect(p.takeProblem(), isNull);
  });

  testWidgets('asks for access, and the demo works without it', (tester) async {
    final c = await pumpDeck(tester, const MusicUpdate(ConnectionStatus.needsAccess));
    await tester.ensureVisible(find.text('Allow access'));
    await tester.tap(find.text('Allow access'));
    expect(c.log, ['access']);
    await tester.ensureVisible(find.text('Try the demo'));
    await tester.tap(find.text('Try the demo'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Peach Soda'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('dropping the needle seeks and plays; lifting it pauses', (tester) async {
    var c = await pumpDeck(tester, MusicUpdate(ConnectionStatus.connected, song()));
    var (o, g) = deck(tester);
    await dragVia(tester, [
      o + g.needleAt(g.restAngle),
      o + g.needleAt(g.angleForProgress(.2)),
      o + g.needleAt(g.angleForProgress(.5)),
    ]);
    expect(c.log.last, 'play');
    final to = int.parse(c.log.first.split(' ').last);
    expect(to, inInclusiveRange(85, 115));
    await tester.pumpWidget(const SizedBox());

    c = await pumpDeck(tester, MusicUpdate(ConnectionStatus.connected, song(playing: true)));
    (o, g) = deck(tester);
    await dragVia(tester, [
      o + g.needleAt(g.angleForProgress(.3)),
      o + g.needleAt(g.angleForProgress(0)),
      o + g.needleAt(g.restAngle) + const Offset(30, 0),
      o + g.needleAt(g.restAngle) + const Offset(60, 0),
    ]);
    expect(c.log, ['pause']);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('turning the record clockwise moves forward', (tester) async {
    final c = await pumpDeck(tester, MusicUpdate(ConnectionStatus.connected, song()));
    final (o, g) = deck(tester);
    final mid = o + g.center, r = g.record * .7;
    await dragVia(tester, [
      for (var a = 3.2; a <= 3.2 + 3.15; a += .15) mid + Offset.fromDirection(a, r),
    ]);
    final to = int.parse(c.log.single.split(' ').last);
    expect(to, inInclusiveRange(63, 67)); // Half a turn is about six seconds.
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('swiping the label skips, tapping the record plays', (tester) async {
    final c = await pumpDeck(tester, MusicUpdate(ConnectionStatus.connected, song()));
    final (o, g) = deck(tester);
    final mid = o + g.center;
    await dragVia(tester, [mid, mid - const Offset(30, 0), mid - const Offset(90, 0)]);
    await dragVia(tester, [mid, mid + const Offset(30, 0), mid + const Offset(90, 0)]);
    await tester.tapAt(mid - Offset(g.record * .7, 0));
    expect(c.log, ['next', 'previous', 'play']);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('says so when the app refuses seeking', (tester) async {
    final c = await pumpDeck(tester, MusicUpdate(ConnectionStatus.connected, song(canSeek: false)));
    final (o, g) = deck(tester);
    final p = o + g.center - Offset(g.record * .7, 0);
    await dragVia(tester, [p, p + const Offset(0, 30), p + const Offset(0, 60)]);
    expect(c.log, isEmpty);
    expect(find.textContaining("Spotify doesn't allow"), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('fits small, landscape and desktop windows', (tester) async {
    for (final s in const [Size(320, 480), Size(740, 340), Size(1280, 800)]) {
      await pumpDeck(tester, MusicUpdate(ConnectionStatus.connected, song()), size: s);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('Change your deck'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Midnight'));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
    }
  });

  test('cover colours follow the artwork and keep text readable', () {
    Uint8List solid(int r, int g, int b) => Uint8List.fromList([
      for (var i = 0; i < 64; i++) ...[r, g, b, 255],
    ]);
    final red = finishFromPixels(solid(200, 20, 20)).plinth;
    expect(red.r, greaterThan(red.g));
    for (var h = 0; h < 360; h += 10) {
      final c = HSVColor.fromAHSV(1, h.toDouble(), .9, .8).toColor().toARGB32();
      final f = finishFromPixels(solid(c >> 16 & 255, c >> 8 & 255, c & 255));
      expect(contrast(f.plinth, f.ink), greaterThan(4.5), reason: 'hue $h');
    }
    // The deck follows the mood too: dark covers give dark decks.
    final night = finishFromPixels(solid(10, 12, 50));
    expect(night.plinth.computeLuminance(), lessThan(.1));
    expect(contrast(night.plinth, night.ink), greaterThan(4.5));
    expect(finishFromPixels(solid(90, 90, 90)).id, 'cover');
    expect(finishFromPixels(Uint8List(0)).id, 'cover');
  });

  test('every deck has readable text', () {
    for (final f in finishes) {
      expect(contrast(f.plinth, f.ink), greaterThan(4.5), reason: f.name);
    }
  });

  testWidgets('changing track swaps the record and settles', (tester) async {
    await pumpDeck(tester, const MusicUpdate(ConnectionStatus.needsAccess));
    await tester.ensureVisible(find.text('Try the demo'));
    await tester.tap(find.text('Try the demo'));
    await tester.pump();
    await tester.pump();
    await tester.ensureVisible(find.byTooltip('Next track'));
    await tester.tap(find.byTooltip('Next track'));
    await tester.pumpAndSettle();
    expect(find.text('Neon Laundry'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
