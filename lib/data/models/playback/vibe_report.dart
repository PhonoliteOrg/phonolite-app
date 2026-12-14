/// How the current VIBE song ended.
enum VibeOutcome {
  /// It played to its end by itself.
  finished('finished'),

  /// It played to its end on repeat at least once before playback moved on.
  repeated('repeated'),

  /// The listener moved on before its end.
  skipped('skipped');

  final String wireName;

  const VibeOutcome(this.wireName);
}

/// What the player tells a VIBE session about the song that was playing.
class VibeReport {
  final String trackId;
  final VibeOutcome outcome;

  /// Audio heard, not the playback position: seeking forward does not count as listening.
  final Duration heard;

  /// Whether the listener has the song liked when it ends.
  final bool liked;

  const VibeReport({required this.trackId, required this.outcome, required this.heard, required this.liked});

  Map<String, dynamic> toJson() => {
    'track_id': trackId,
    'outcome': outcome.wireName,
    if (outcome == VibeOutcome.skipped) 'heard_ms': heard.inMilliseconds,
    'liked': liked,
  };
}
