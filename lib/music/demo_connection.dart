import 'dart:async';
import 'dart:typed_data';

import 'music_connection.dart';
import 'now_playing.dart';

/// A few silent, made-up records so the deck can be tried without any music.
/// Now and then there is a pretend advertisement, to show the coffee break.
class DemoConnection implements MusicConnection {
  DemoConnection({this.now = DateTime.now, Future<List<Uint8List>>? covers}) {
    covers?.then((c) {
      _covers = c;
      if (!_state.isAd) _emit(_load(position: _state.positionAt(now()), playing: _state.playing));
    }, onError: (Object _) {}); // Without covers the records keep a plain label.
  }

  static const adLength = Duration(seconds: 9);

  final DateTime Function() now;
  final _out = StreamController<MusicUpdate>.broadcast();
  List<Uint8List> _covers = const [];
  static const _records = [
    ('Peach Soda', Duration(minutes: 3, seconds: 48)),
    ('Neon Laundry', Duration(minutes: 2, seconds: 56)),
    ('Moon Jelly', Duration(minutes: 5, seconds: 12)),
    ('Bus Stop Disco', Duration(minutes: 3, seconds: 21)),
    ('Lemon Static', Duration(minutes: 4, seconds: 5)),
    ('Paper Tigers', Duration(minutes: 3, seconds: 2)),
    ('Slow Elevator', Duration(minutes: 6, seconds: 17)),
    ('Grape Signal', Duration(minutes: 2, seconds: 44)),
  ];
  int _at = 0, _played = 0;
  Timer? _ad;
  late NowPlaying _state = _load();

  Uint8List? _cover(int i) => i < _covers.length ? _covers[i] : null;

  NowPlaying _load({Duration position = Duration.zero, bool playing = false}) => NowPlaying(
    title: _records[_at].$1,
    artist: 'Demo record, no sound',
    source: 'Demo',
    art: _cover(_at),
    position: position,
    duration: _records[_at].$2,
    playing: playing,
    updatedAt: now(),
    canSeek: true,
    canSkipNext: true,
    canSkipPrevious: true,
    id: '$_at',
  );

  MusicUpdate get _update => MusicUpdate(ConnectionStatus.connected, _state, const [], [
    for (var i = 1; i < _records.length; i++)
      ShelfItem(
        id: '${(_at + i) % _records.length}',
        title: _records[(_at + i) % _records.length].$1,
        artist: 'Demo record',
        art: _cover((_at + i) % _records.length),
      ),
  ]);

  void _emit(NowPlaying s) {
    _state = s;
    _out.add(_update);
  }

  void _set({Duration? position, bool? playing}) => _emit(
    _state.copyWith(
      position: position ?? _state.positionAt(now()),
      playing: playing,
      updatedAt: now(),
    ),
  );

  void _change(int to) {
    if (_state.isAd) return; // Like the real thing: no skipping.
    final playing = _state.playing;
    _at = to % _records.length;
    _played++;
    if (_played % 3 != 0 || !playing) return _emit(_load(playing: playing));
    _emit(
      NowPlaying(
        title: 'Advertisement',
        artist: '',
        source: 'Demo',
        position: Duration.zero,
        duration: adLength,
        playing: true,
        updatedAt: now(),
        isAd: true,
      ),
    );
    _ad = Timer(adLength, () => _emit(_load(playing: true)));
  }

  @override
  Stream<MusicUpdate> get updates => Stream.multi((out) {
    out.add(_update);
    final sub = _out.stream.listen(out.add);
    out.onCancel = () {
      _ad?.cancel();
      if (_state.isAd) _state = _load();
      return sub.cancel();
    };
  });

  @override
  Future<void> requestAccess() async {}
  @override
  Future<void> play() async => _state.isAd ? null : _set(playing: true);
  @override
  Future<void> pause() async => _state.isAd ? null : _set(playing: false);
  @override
  Future<void> seek(Duration position) async => _set(position: position);
  @override
  Future<void> next() async => _change(_at + 1);
  @override
  Future<void> previous() async => _change(_at - 1);
  @override
  Future<void> playUpNext(ShelfItem item) async => _change(int.parse(item.id));
  @override
  Future<bool> playAgain(ShelfItem item) async {
    await playUpNext(item);
    return false;
  }

  @override
  Future<void> select(String? source) async {}
  @override
  Future<void> start(String source) => play();
  @override
  Future<bool> search(String words) async => false;
  @override
  Future<void> install(String source) async {}
  @override
  Future<String?> report() async => null;
}
