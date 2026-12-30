import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'browser_feed.dart';
import 'music_connection.dart';
import 'now_playing.dart';

/// Waits for our browser extension to call, on this computer only.
class BrowserServer implements BrowserFeed {
  BrowserServer({this.port = defaultPort, this.now = DateTime.now});

  static const defaultPort = 47823;

  /// Follows from the "key" in extension/manifest.json. Web pages can reach
  /// this port too, so nobody else is let in.
  static const extensionOrigin = 'chrome-extension://kkpkcbhgjahdebphieleilfamfnodokn';

  final int port;
  final DateTime Function() now;
  final _covers = <String, Uint8List>{};
  static const _keep = 80;

  WebSocket? _socket;
  Map<String, dynamic>? _state;
  HttpServer? _server;
  late final _out = StreamController<MusicUpdate?>.broadcast(onListen: _open);

  @override
  Stream<MusicUpdate?> get updates => _out.stream;

  Future<void> _open() async {
    if (_server != null) return;
    try {
      final server = _server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
      server.listen(_answer);
    } on SocketException {
      // Another copy of the app is already listening.
    }
  }

  Future<void> close() async {
    await _socket?.close();
    await _server?.close(force: true);
  }

  Future<void> _answer(HttpRequest request) async {
    final ours =
        request.headers.value('origin') == extensionOrigin &&
        request.headers.value('host') == '127.0.0.1:$port' &&
        WebSocketTransformer.isUpgradeRequest(request);
    if (!ours) {
      request.response.statusCode = HttpStatus.forbidden;
      return request.response.close();
    }
    final socket = await WebSocketTransformer.upgrade(request);
    unawaited(_socket?.close());
    _socket = socket;
    final hello = Timer.periodic(
      const Duration(seconds: 15),
      (_) => socket.add('{"type":"hello"}'),
    );
    socket.listen(
      _hear,
      onError: (Object _) {},
      onDone: () {
        hello.cancel();
        if (_socket != socket) return;
        _socket = null;
        _state = null;
        _out.add(null);
      },
    );
  }

  void _hear(dynamic message) {
    try {
      final m = jsonDecode(message as String) as Map<String, dynamic>;
      switch (m['type']) {
        case 'state':
          _state = m['state'] as Map<String, dynamic>?;
          _out.add(_update());
        case 'art':
          _covers[m['url'] as String] = base64Decode(m['data'] as String);
          if (_covers.length > _keep) _covers.remove(_covers.keys.first);
          _out.add(_update());
      }
    } on Object {
      // Not something we understand. Wait for the next message.
    }
  }

  DateTime _heardAt = DateTime(0);
  Object? _heard;

  MusicUpdate _update() {
    final s = _state;
    if (s == null) return const MusicUpdate(ConnectionStatus.connected);
    // A cover can arrive long after the position it came with.
    if (!identical(s, _heard)) {
      _heard = s;
      _heardAt = now();
    }
    Duration seconds(String key) =>
        Duration(milliseconds: (((s[key] as num?) ?? 0) * 1000).round().clamp(0, 1 << 40));
    String words(Map<dynamic, dynamic> from, String key) => from[key] as String? ?? '';
    final ad = s['ad'] == true;
    return MusicUpdate(
      ConnectionStatus.connected,
      NowPlaying(
        title: words(s, 'title'),
        artist: words(s, 'artist'),
        album: words(s, 'album'),
        source: 'YouTube Music',
        sourceId: youtubeSource,
        art: _covers[s['art']],
        position: seconds('position'),
        duration: seconds('duration'),
        playing: s['playing'] == true,
        updatedAt: _heardAt,
        canSeek: !ad,
        canSkipNext: !ad,
        canSkipPrevious: !ad,
        isAd: ad,
        id: words(s, 'id'),
      ),
      const [],
      [
        for (final q in (s['upNext'] as List? ?? const []).cast<Map<String, dynamic>>())
          ShelfItem(
            id: '${q['index']}',
            title: words(q, 'title'),
            artist: words(q, 'artist'),
            source: youtubeSource,
            art: _covers[q['art']],
          ),
      ],
    );
  }

  @override
  void send(String command, [Object? value]) =>
      _socket?.add(jsonEncode({'type': 'command', 'name': command, 'value': value}));
}
