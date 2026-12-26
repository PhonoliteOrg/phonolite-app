import 'dart:typed_data';

class NativeNowPlayingSnapshot {
  final int epoch;
  final String trackId;
  final String title;
  final String artist;
  final String album;
  final Duration duration;
  final Duration position;

  /// Whether the user wants playback, which stays true through a stall.
  final bool isPlaying;

  /// Whether wanted playback is waiting for audio, so its position is not advancing.
  final bool isBuffering;
  final bool liked;
  final String artworkKey;
  final String? artworkUrl;
  final int? sessionRevision;
  final String? artworkPath;
  final Uint8List? artworkBytes;

  const NativeNowPlayingSnapshot({
    required this.epoch,
    required this.trackId,
    required this.title,
    required this.artist,
    required this.album,
    required this.duration,
    required this.position,
    required this.isPlaying,
    required this.isBuffering,
    required this.liked,
    required this.artworkKey,
    this.artworkUrl,
    this.sessionRevision,
    this.artworkPath,
    this.artworkBytes,
  });
}
