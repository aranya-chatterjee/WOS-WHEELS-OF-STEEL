import 'dart:async';

import 'browser_feed.dart';
import 'music_connection.dart';

/// The system's view of what is playing, together with the browser extension's.
/// For YouTube Music the extension knows more, so it wins when it is there.
class CombinedConnection implements MusicConnection {
  CombinedConnection(this.system, this.browser, {this.openYouTube});

  final MusicConnection system;
  final BrowserFeed browser;

  /// Opens YouTube Music, where the system connection doesn't know how.
  final Future<void> Function()? openYouTube;

  MusicUpdate? _fromSystem, _fromBrowser;
  String? _chosen;
  bool _useBrowser = false;
  StreamSubscription<Object?>? _a, _b;

  late final StreamController<MusicUpdate> _out = StreamController(
    onListen: () {
      _a = system.updates.listen((u) {
        _fromSystem = u;
        _merge();
      }, onError: _out.addError);
      _b = browser.updates.listen((u) {
        _fromBrowser = u;
        _merge();
      });
    },
    onCancel: () async {
      await _a?.cancel();
      await _b?.cancel();
    },
  );

  @override
  Stream<MusicUpdate> get updates => _out.stream;

  void _merge() {
    final s = _fromSystem, b = _fromBrowser;
    final web = b?.nowPlaying, native = s?.nowPlaying;
    _useBrowser =
        web != null &&
        switch (_chosen) {
          youtubeSource => true,
          null =>
            native == null || native.sourceId == youtubeSource || (web.playing && !native.playing),
          _ => false,
        };
    final sources = [
      ...?s?.sources,
      if (!(s?.sources ?? const []).any((x) => x.id == youtubeSource))
        const MusicSource(youtubeSource, 'YouTube Music'),
    ];
    final youtube = _chosen == youtubeSource || native?.sourceId == youtubeSource;
    if (_useBrowser) {
      // What the system can't see for itself is still worth playing.
      _out.add(MusicUpdate(ConnectionStatus.connected, web, sources, b!.upNext));
      return;
    }
    if (s == null) return;
    _out.add(
      MusicUpdate(
        _chosen == youtubeSource ? ConnectionStatus.connected : s.status,
        native,
        sources,
        s.upNext,
        s.canSearch,
        youtube && b == null,
      ),
    );
  }

  Future<void> _do(String command, Future<void> Function() otherwise, [Object? value]) async =>
      _useBrowser ? browser.send(command, value) : await otherwise();

  @override
  Future<void> requestAccess() => system.requestAccess();
  @override
  Future<void> play() => _do('play', system.play);
  @override
  Future<void> pause() => _do('pause', system.pause);
  @override
  Future<void> next() => _do('next', system.next);
  @override
  Future<void> previous() => _do('previous', system.previous);
  @override
  Future<void> seek(Duration to) => _do('seek', () => system.seek(to), to.inMilliseconds / 1000);
  @override
  Future<void> playUpNext(ShelfItem item) =>
      _do('playUpNext', () => system.playUpNext(item), int.tryParse(item.id));

  @override
  Future<void> select(String? source) async {
    _chosen = source;
    await system.select(source);
    _merge();
  }

  @override
  Future<void> start(String source) async {
    if (source != youtubeSource) return system.start(source);
    if (_fromBrowser?.nowPlaying != null) return browser.send('play');
    final open = openYouTube;
    open == null ? await system.start(source) : await open();
  }

  @override
  Future<bool> playAgain(ShelfItem item) => system.playAgain(item);
  @override
  Future<bool> search(String words) => system.search(words);
  @override
  Future<void> install(String source) => system.install(source);
  @override
  Future<String?> report() => system.report();
}
