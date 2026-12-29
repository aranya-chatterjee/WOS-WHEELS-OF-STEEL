import 'dart:async';

import 'package:flutter/foundation.dart';

import 'music_connection.dart';
import 'now_playing.dart';

/// Holds the current track for the UI and sends commands to the active
/// connection. Changes show immediately, then the music app's next report wins.
class Player extends ChangeNotifier {
  Player({required this.demo, this.device, this.clock = DateTime.now}) {
    _use(device ?? demo);
  }

  /// Null when this platform has no music connection yet.
  final MusicConnection? device;
  final MusicConnection demo;
  final DateTime Function() clock;

  late MusicConnection _active;
  StreamSubscription<MusicUpdate>? _sub;
  ConnectionStatus _status = ConnectionStatus.connected;
  NowPlaying? _track;
  String? _problem;

  bool get isDemo => identical(_active, demo);
  ConnectionStatus get status => device == null ? ConnectionStatus.unsupported : _status;
  NowPlaying? get track => _track;
  Duration get position => _track?.positionAt(clock()) ?? Duration.zero;

  /// 0 at the start of the record, 1 at the end.
  double get progress {
    final d = _track?.duration ?? Duration.zero;
    return d == Duration.zero ? 0 : position.inMicroseconds / d.inMicroseconds;
  }

  /// Returns a pending message once, then forgets it.
  String? takeProblem() {
    final p = _problem;
    _problem = null;
    return p;
  }

  void useDemo() => _use(demo);
  void useDevice() => _use(device ?? demo);

  void _use(MusicConnection c) {
    _sub?.cancel();
    _active = c;
    _track = null;
    _sub = c.updates.listen((u) {
      _status = u.status;
      _track = u.nowPlaying;
      notifyListeners();
    }, onError: (Object _) => _fail('Lost contact with your music app.'));
    notifyListeners();
  }

  void _fail(String message) {
    _problem = message;
    notifyListeners();
  }

  Future<void> _send(Future<void> Function() command) async {
    final before = _track;
    try {
      await command();
    } catch (_) {
      if (identical(_track, _guess)) _track = before;
      _fail("Your music app didn't respond.");
    }
  }

  NowPlaying? _guess;
  void _assume({Duration? position, bool? playing}) {
    final t = _track;
    if (t == null) return;
    _track = _guess = t.copyWith(
      position: position ?? t.positionAt(clock()),
      playing: playing,
      updatedAt: clock(),
    );
    notifyListeners();
  }

  Future<void> connect() => _send(_active.requestAccess);

  Future<void> play() {
    final sent = _send(_active.play);
    _assume(playing: true);
    return sent;
  }

  Future<void> pause() {
    final sent = _send(_active.pause);
    _assume(playing: false);
    return sent;
  }

  Future<void> next() => _send(_active.next);
  Future<void> previous() => _send(_active.previous);

  Future<void> seek(Duration to) async {
    final t = _track;
    if (t == null || !t.seekable) return;
    final p = to < Duration.zero ? Duration.zero : (to > t.duration ? t.duration : to);
    final sent = _send(() => _active.seek(p));
    _assume(position: p);
    return sent;
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
