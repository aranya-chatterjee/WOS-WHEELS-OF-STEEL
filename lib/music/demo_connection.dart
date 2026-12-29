import 'dart:async';

import 'music_connection.dart';
import 'now_playing.dart';

/// A silent, made-up record so the deck can be tried without any music.
class DemoConnection implements MusicConnection {
  DemoConnection({this.now = DateTime.now});

  final DateTime Function() now;
  final _out = StreamController<MusicUpdate>.broadcast();
  static const _sides = [
    ('Demo record, side A', Duration(minutes: 3, seconds: 48)),
    ('Demo record, side B', Duration(minutes: 5, seconds: 12)),
  ];
  int _side = 0;
  late NowPlaying _state = _load();

  NowPlaying _load({bool playing = false}) => NowPlaying(
    title: _sides[_side].$1,
    artist: 'No sound, just for trying the deck',
    source: 'Demo',
    position: Duration.zero,
    duration: _sides[_side].$2,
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

  @override
  Stream<MusicUpdate> get updates async* {
    yield MusicUpdate(ConnectionStatus.connected, _state);
    yield* _out.stream;
  }

  @override
  Future<void> requestAccess() async {}
  @override
  Future<void> play() async => _set(playing: true);
  @override
  Future<void> pause() async => _set(playing: false);
  @override
  Future<void> seek(Duration position) async => _set(position: position);
  @override
  Future<void> next() async {
    _side = (_side + 1) % _sides.length;
    _emit(_load(playing: _state.playing));
  }

  @override
  Future<void> previous() => next();
}
