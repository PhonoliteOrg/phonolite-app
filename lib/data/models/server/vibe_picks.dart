import 'package:phonolite_app/data/models/library/track.dart';

/// A VIBE session's answer: the song to play next, and the song after it if that one plays through.
class VibePicks {
  final String sessionId;

  /// The step the next request about this session must carry.
  final int step;

  final Track pick;

  /// The song after [pick] if [pick] plays through, for gapless playback. A skip of [pick] discards it.
  final Track? afterFinish;

  const VibePicks({required this.sessionId, required this.step, required this.pick, this.afterFinish});

  factory VibePicks.fromJson(Map<String, dynamic> json) {
    final afterFinish = json['after_finish'];

    return VibePicks(
      sessionId: json['session_id'] as String,
      step: (json['step'] as num).toInt(),
      pick: Track.fromJson(Map<String, dynamic>.from(json['pick'] as Map)),
      afterFinish: afterFinish is Map ? Track.fromJson(Map<String, dynamic>.from(afterFinish)) : null,
    );
  }

  /// The same answer with each track replaced by [project], for adding the account's likes and playlists.
  VibePicks withTracks(Track Function(Track) project) {
    final next = afterFinish;

    return VibePicks(
      sessionId: sessionId,
      step: step,
      pick: project(pick),
      afterFinish: next == null ? null : project(next),
    );
  }
}
