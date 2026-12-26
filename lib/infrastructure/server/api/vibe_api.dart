import 'package:phonolite_app/data/models/playback/vibe_report.dart';
import 'package:phonolite_app/data/models/server/vibe_picks.dart';
import 'package:phonolite_app/infrastructure/server/api/json_api_endpoint.dart';
import 'package:phonolite_app/infrastructure/server/transport/api_transport.dart';

/// VIBE shuffle sessions on the server. Every request after the first carries the step of the latest answer, so the
/// server answers a repeated request without applying it twice.
class VibeApi extends JsonApiEndpoint {
  /// How long starting a session may take. The first session after the server starts can wait for the server to read
  /// every indexed track.
  static const Duration sessionStartTimeout = Duration(seconds: 30);

  VibeApi(super.transport);

  /// Starts this device's session, replacing its previous one. With [startTrackId], the session starts from that
  /// song and the answer's pick follows it; otherwise the pick plays now.
  Future<VibePicks> createSession({required String clientId, String? startTrackId}) => postValue(
    '/library/vibe/sessions',
    {'client_id': clientId, if (startTrackId != null) 'start_track_id': startTrackId},
    VibePicks.fromJson,
    timeout: sessionStartTimeout,
  );

  /// Reports how the session's current song ended and returns the next song.
  Future<VibePicks> next(String sessionId, {required String clientId, required int step, required VibeReport report}) =>
      postValue('/library/vibe/sessions/${ApiTransport.encodePathSegment(sessionId)}/next', {
        'client_id': clientId,
        'step': step,
        ...report.toJson(),
      }, VibePicks.fromJson);

  /// Starts the session again from [trackId], which the listener tapped and which plays now.
  Future<VibePicks> restart(String sessionId, {required String clientId, required int step, required String trackId}) =>
      postValue('/library/vibe/sessions/${ApiTransport.encodePathSegment(sessionId)}/restart', {
        'client_id': clientId,
        'step': step,
        'track_id': trackId,
      }, VibePicks.fromJson);

  /// Ends the session. The server also drops idle sessions, so callers treat this as best effort.
  Future<void> endSession(String sessionId, {required String clientId}) async {
    final id = ApiTransport.encodePathSegment(sessionId);
    final client = Uri.encodeQueryComponent(clientId);
    final uri = Uri.parse('${transport.baseUrl}/library/vibe/sessions/$id?client_id=$client');
    final headers = transport.buildHeaders();
    await transport.sendBuffered('DELETE', uri, configure: (request) => request.headers.addAll(headers));
  }
}
