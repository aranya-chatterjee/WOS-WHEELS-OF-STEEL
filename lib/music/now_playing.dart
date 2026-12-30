import 'dart:typed_data';

/// What a music app is doing right now, and what it lets us control.
class NowPlaying {
  const NowPlaying({
    required this.title,
    required this.artist,
    this.album = '',
    this.source = '',
    this.art,
    required this.position,
    required this.duration,
    required this.playing,
    required this.updatedAt,
    this.speed = 1,
    this.canSeek = false,
    this.canSkipNext = false,
    this.canSkipPrevious = false,
    this.isAd = false,
    this.id = '',
    this.sourceId = '',
    this.canReplay = false,
  });

  final String title, artist, album;

  /// Name of the app the music comes from, such as "Spotify".
  final String source;
  final Uint8List? art;

  /// Position at [updatedAt]; use [positionAt] for the live value.
  final Duration position;
  final Duration duration;
  final bool playing;
  final DateTime updatedAt;
  final double speed;
  final bool canSeek, canSkipNext, canSkipPrevious;

  /// The music app is playing an advertisement.
  final bool isAd;

  /// The app's own name for this track, if it gives one.
  final String id;
  final String sourceId;

  /// Whether the app can be asked for this track again later.
  final bool canReplay;

  bool get seekable => !isAd && canSeek && duration > Duration.zero;

  Duration positionAt(DateTime now) {
    var p = position;
    if (playing) p += now.difference(updatedAt) * speed;
    if (p < Duration.zero) return Duration.zero;
    return duration > Duration.zero && p > duration ? duration : p;
  }

  NowPlaying copyWith({Duration? position, bool? playing, DateTime? updatedAt}) => NowPlaying(
    title: title,
    artist: artist,
    album: album,
    source: source,
    art: art,
    position: position ?? this.position,
    duration: duration,
    playing: playing ?? this.playing,
    updatedAt: updatedAt ?? this.updatedAt,
    speed: speed,
    canSeek: canSeek,
    canSkipNext: canSkipNext,
    canSkipPrevious: canSkipPrevious,
    isAd: isAd,
    id: id,
    sourceId: sourceId,
    canReplay: canReplay,
  );
}
