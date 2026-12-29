import 'dart:async';
import 'dart:typed_data';

import 'music_connection.dart';
import 'now_playing.dart';

/// A few silent, made-up records so the deck can be tried without any music.
class DemoConnection implements MusicConnection {
  DemoConnection({this.now = DateTime.now, Future<List<Uint8List>>? covers}) {
    covers?.then((c) {
      _covers = c;
      _emit(_load(position: _state.positionAt(now()), playing: _state.playing));
    }, onError: (Object _) {}); // Without covers the records keep a plain label.
  }

  final DateTime Function() now;
  final _out = StreamController<MusicUpdate>.broadcast();
  List<Uint8List> _covers = const [];
  static const _records = [
    ('Peach Soda', Duration(minutes: 3, seconds: 48)),
    ('Neon Laundry', Duration(minutes: 2, seconds: 56)),
    ('Moon Jelly', Duration(minutes: 5, seconds: 12)),
    ('Bus Stop Disco', Duration(minutes: 3, seconds: 21)),
  ];
  int _at = 0;
  late NowPlaying _state = _load();

  NowPlaying _load({Duration position = Duration.zero, bool playing = false}) => NowPlaying(
    title: _records[_at].$1,
    artist: 'Demo record, no sound',
    source: 'Demo',
    art: _at < _covers.length ? _covers[_at] : null,
    position: position,
    duration: _records[_at].$2,
    playing: playing,
    updatedAt: now(),
    canSeek: true,
    canSkipNext: true,
    canSkipPrevious: true,
  );

  void _emit(NowPlaying s) {
    _state = s;
    _out.add(MusicUpdate(ConnectionStatus.connected, s));
  }

  void _set({Duration? position, bool? playing}) => _emit(
    _state.copyWith(
      position: position ?? _state.positionAt(now()),
      playing: playing,
      updatedAt: now(),
    ),
  );

  void _change(int by) {
    _at = (_at + by) % _records.length;
    _emit(_load(playing: _state.playing));
  }

  @override
  Stream<MusicUpdate> get updates => Stream.multi((out) {
    out.add(MusicUpdate(ConnectionStatus.connected, _state));
    final sub = _out.stream.listen(out.add);
    out.onCancel = sub.cancel;
  });

  @override
  Future<void> requestAccess() async {}
  @override
  Future<void> play() async => _set(playing: true);
  @override
  Future<void> pause() async => _set(playing: false);
  @override
  Future<void> seek(Duration position) async => _set(position: position);
  @override
  Future<void> next() async => _change(1);
  @override
  Future<void> previous() async => _change(-1);
}
