import 'dart:async';

import 'package:flutter/foundation.dart';

import 'music_connection.dart';
import 'now_playing.dart';

/// Holds the current track for the UI and sends commands to the active
/// connection. Changes show immediately, then the music app's next report wins.
class Player extends ChangeNotifier {
  Player({
    required this.demo,
    this.device,
    this.clock = DateTime.now,
    String? source,
    this.onSourceChosen,
  }) : _chosen = source {
    if (source != null) device?.select(source).catchError((Object _) {});
    _use(device ?? demo);
  }

  /// Null when this platform has no music connection yet.
  final MusicConnection? device;
  final MusicConnection demo;
  final DateTime Function() clock;

  /// Lets the choice of music app be remembered between launches.
  final void Function(String?)? onSourceChosen;

  static const _shelfSize = 20;
  String? _chosen, _starting;
  Timer? _startTimeout;
  List<MusicSource> _sources = const [];
  List<ShelfItem> _upNext = const [];
  final List<ShelfItem> _recent = [];
  bool _canSearch = false, _offerExtension = false;

  /// Music apps the user can pick from.
  List<MusicSource> get sources => _sources;

  /// The one they picked, or null to follow whatever is playing.
  MusicSource? get chosen => _sources.where((s) => s.id == _chosen).firstOrNull;

  /// The app being started, until its music arrives.
  MusicSource? get starting => _sources.where((s) => s.id == _starting).firstOrNull;
  bool get canSearch => !isDemo && _canSearch;
  bool get offerExtension => !isDemo && _offerExtension;

  /// What plays next, if the music app tells us.
  List<ShelfItem> get upNext => _upNext;

  /// Records played since the app was opened, latest first, without the current
  /// one. Kept in memory only.
  List<ShelfItem> get recent {
    final t = _track;
    return [
      for (final r in _recent)
        if (t == null || r.title != t.title || r.artist != t.artist) r,
    ];
  }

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
    _upNext = const [];
    _recent.clear();
    _doneStarting();
    _sub = c.updates.listen((u) {
      _status = u.status;
      _track = u.nowPlaying;
      _sources = u.sources;
      _upNext = u.upNext;
      _canSearch = u.canSearch;
      _offerExtension = u.offerExtension;
      _remember(u.nowPlaying);
      if ((u.nowPlaying?.playing ?? false) && u.nowPlaying!.sourceId == _starting) _doneStarting();
      notifyListeners();
    }, onError: (Object _) => _fail('Lost contact with your music app.'));
    notifyListeners();
  }

  void _fail(String message) {
    _problem = message;
    notifyListeners();
  }

  Future<void> _send(
    Future<void> Function() command, {
    String problem = "Your music app didn't respond.",
  }) async {
    final before = _track;
    try {
      await command();
    } catch (_) {
      if (identical(_track, _guess)) _track = before;
      _doneStarting();
      _fail(problem);
    }
  }

  void _remember(NowPlaying? t) {
    if (t == null || t.isAd || t.title.isEmpty) return;
    _recent.removeWhere((r) => r.title == t.title && r.artist == t.artist);
    _recent.insert(
      0,
      ShelfItem(
        // An empty id tells the shelf that this one is only for show.
        id: t.canReplay ? (t.id.isEmpty ? t.title : t.id) : '',
        title: t.title,
        artist: t.artist,
        source: t.sourceId,
        art: t.art,
      ),
    );
    if (_recent.length > _shelfSize) _recent.removeLast();
  }

  void _doneStarting() {
    _startTimeout?.cancel();
    _starting = null;
  }

  /// Follow only [source] and get it playing, or follow anything if null.
  Future<void> choose(MusicSource? source) async {
    if (source != null && !source.installed) {
      return _send(() => _active.install(source.id), problem: "Couldn't open the Play Store.");
    }
    _chosen = source?.id;
    onSourceChosen?.call(_chosen);
    _doneStarting();
    await _send(() => _active.select(source?.id));
    if (source == null) return notifyListeners();
    _starting = source.id;
    _startTimeout = Timer(const Duration(seconds: 25), () {
      _starting = null;
      _fail('${source.name} didn\'t start. Open it, play a song, then come back.');
    });
    notifyListeners();
    await _send(() => _active.start(source.id), problem: "Couldn't open ${source.name}.");
  }

  Future<void> playUpNext(ShelfItem item) => _send(() => _active.playUpNext(item));
  Future<void> playAgain(ShelfItem item) => _find(() => _active.playAgain(item), item.source);
  Future<void> search(String words) =>
      _find(() => _active.search(words), _chosen ?? _track?.sourceId);

  Future<void> _find(Future<bool> Function() command, String? source) {
    final name = _sources.where((s) => s.id == source).firstOrNull?.name ?? 'your music app';
    return _send(() async {
      if (await command()) _fail('Pick it in $name, then come back here.');
    }, problem: "Couldn't search in $name.");
  }

  Future<String?> report() => _active.report();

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
    _startTimeout?.cancel();
    super.dispose();
  }
}
