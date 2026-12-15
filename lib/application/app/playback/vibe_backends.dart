part of '../app_controller.dart';

/// VIBE cannot play in a scope right now, for the reason in [message].
final class _VibeUnavailable implements Exception {
  final String message;

  const _VibeUnavailable(this.message);

  @override
  String toString() => message;
}

/// The session behind a deck is gone or has moved on without it, so a new session takes over.
final class _VibeSessionLost implements Exception {
  const _VibeSessionLost();
}

/// Where VIBE sessions run for one scope: on the server when streaming, or on the device over downloaded songs. Both
/// answer with [VibePicks], so one deck and coordinator serve both.
abstract class _VibeBackend {
  ActionScope get scope;

  /// The revision answers depend on. [isCurrent] says whether an answer for a request made at [revision] still applies.
  int get revision;

  bool isCurrent(int revision);

  /// The ID the backend knows [track] by.
  String idOf(Track track);

  /// Whether the listener likes [track], for a song that is not playing.
  bool liked(Track track);

  /// The track with ID [trackId], which the listener tapped.
  Future<Track> tapped(String trackId);

  PlaybackQueueSource get queueSource;

  OfflineQueueSource get offlineQueueSource;

  /// Starts a session after [from], or from nothing. Throws [_VibeUnavailable] when VIBE cannot play in this scope.
  Future<VibePicks> create(Track? from);

  /// Throws [_VibeSessionLost] when the session is gone or moved on.
  Future<VibePicks> report(String sessionId, {required int step, required VibeReport report});

  /// Throws [_VibeSessionLost] when the session is gone or moved on.
  Future<VibePicks> restart(String sessionId, {required int step, required String trackId});

  /// Ends a session started at [revision], without waiting.
  void end(String sessionId, int revision);
}

/// VIBE sessions on the server.
final class _ServerVibeBackend implements _VibeBackend {
  final AppController _host;

  _ServerVibeBackend(this._host);

  ServerConnection get _connection => _host.connection;

  String get _clientId => _host._shuffleCoordinator._serverClientId;

  @override
  ActionScope get scope => ActionScope.server;

  @override
  int get revision => _connection.sessionRevision;

  @override
  bool isCurrent(int revision) => _host._sessionCoordinator._isServerSessionCurrent(revision);

  @override
  String idOf(Track track) => track.serverTrackId ?? track.id;

  @override
  bool liked(Track track) => _connection.projectServerTrack(track).liked;

  @override
  Future<Track> tapped(String trackId) => _connection.fetchTrackById(trackId);

  @override
  PlaybackQueueSource get queueSource => PlaybackQueueSource.none;

  @override
  OfflineQueueSource get offlineQueueSource => OfflineQueueSource.none;

  @override
  Future<VibePicks> create(Track? from) async {
    try {
      return await _connection.createVibeSession(clientId: _clientId, startTrackId: from == null ? null : idOf(from));
    } on ApiException catch (error) {
      // The server answers 409 to new sessions only while an administrator has VIBE turned off.
      if (error.statusCode == 409) {
        throw const _VibeUnavailable('VIBE shuffle is turned off on this server');
      }

      rethrow;
    }
  }

  @override
  Future<VibePicks> report(String sessionId, {required int step, required VibeReport report}) =>
      _sessionCall(() => _connection.reportVibeSong(sessionId, clientId: _clientId, step: step, report: report));

  @override
  Future<VibePicks> restart(String sessionId, {required int step, required String trackId}) =>
      _sessionCall(() => _connection.restartVibeSession(sessionId, clientId: _clientId, step: step, trackId: trackId));

  @override
  void end(String sessionId, int revision) {
    if (revision != _connection.sessionRevision || !_connection.hasCredential) {
      return;
    }

    unawaited(
      _connection
          .endVibeSession(sessionId, clientId: _clientId)
          .catchError((Object error) => AppLogger.debug('VIBE session cleanup skipped: $error')),
    );
  }

  /// A session the server dropped answers 404, and one whose step moved on answers 409.
  static Future<VibePicks> _sessionCall(Future<VibePicks> Function() call) async {
    try {
      return await call();
    } on ApiException catch (error) {
      if (error.statusCode == 404 || error.statusCode == 409) {
        throw const _VibeSessionLost();
      }

      rethrow;
    }
  }
}

/// VIBE sessions on the device, over the downloaded songs whose servers sent VIBE vectors. One session runs at a time;
/// starting another ends it.
final class _DeviceVibeBackend implements _VibeBackend {
  final AppController _host;
  final VibePickerStarter _startPicker;
  final _random = Random();

  VibePicker? _picker;
  String? _sessionId;
  VibeDeviceCatalogue? _catalogue;
  int _step = 0;
  int _sessions = 0;
  bool _ready = false;

  _DeviceVibeBackend(this._host, this._startPicker);

  /// Whether the downloaded songs were enough for VIBE when last checked.
  bool get ready => _ready;

  /// Checks whether the downloaded songs are enough for VIBE now.
  Future<bool> refresh() async => (await _readCatalogue()).playable;

  @override
  ActionScope get scope => ActionScope.local;

  // A session on the device does not depend on the server connection.
  @override
  int get revision => 0;

  @override
  bool isCurrent(int revision) => true;

  @override
  String idOf(Track track) => VibeDeviceCatalogue.idOf(track);

  @override
  bool liked(Track track) => _host._localTrackIsLiked(idOf(track));

  @override
  Future<Track> tapped(String trackId) async {
    for (final track in _host.offlineTracks) {
      if (track.id == trackId || track.localId == trackId) {
        return track;
      }
    }

    throw StateError('Downloaded track is not available on this device.');
  }

  @override
  PlaybackQueueSource get queueSource => PlaybackQueueSource.offline;

  @override
  OfflineQueueSource get offlineQueueSource => OfflineQueueSource.tracks;

  @override
  Future<VibePicks> create(Track? from) async {
    final catalogue = await _readCatalogue();
    if (!catalogue.playable) {
      throw const _VibeUnavailable(
        'VIBE needs ${VibeDeviceCatalogue.minimumSongs} downloaded songs from a server with VIBE turned on',
      );
    }

    _close();
    final startId = from == null ? null : idOf(from);
    final picker = await _startPicker(catalogue.songs, startId: startId, seed: _random.nextInt(1 << 32));
    if (picker == null) {
      throw const _VibeUnavailable('VIBE found no downloaded song it can play');
    }

    _picker = picker;
    _catalogue = catalogue;
    _sessionId = 'device-${++_sessions}';
    _step = 1;

    return _picks(picker.choice);
  }

  @override
  Future<VibePicks> report(String sessionId, {required int step, required VibeReport report}) async {
    final picker = _session(sessionId, step);
    if (report.trackId != idOf(_catalogue!.tracks[picker.choice.current])) {
      throw const _VibeSessionLost();
    }

    final ending = switch (report.outcome) {
      VibeOutcome.finished => VibeEnding.finished,
      VibeOutcome.repeated => VibeEnding.repeated,
      VibeOutcome.skipped => VibeEnding.skipped,
    };

    return _answer(picker, await _call(picker, () => picker.next(ending, heard: report.heard, liked: report.liked)));
  }

  @override
  Future<VibePicks> restart(String sessionId, {required int step, required String trackId}) async {
    final picker = _session(sessionId, step);

    return _answer(picker, await _call(picker, () => picker.restart(trackId)));
  }

  @override
  void end(String sessionId, int revision) {
    if (sessionId == _sessionId) {
      _close();
    }
  }

  /// The picker of the session [sessionId] at [step], or [_VibeSessionLost] when that is not the session in play.
  VibePicker _session(String sessionId, int step) {
    final picker = _picker;
    if (picker == null || sessionId != _sessionId || step != _step) {
      throw const _VibeSessionLost();
    }

    return picker;
  }

  /// Runs a picker call. A picker that failed is unusable, so it is closed and a new session takes over.
  Future<VibeChoice?> _call(VibePicker picker, Future<VibeChoice?> Function() call) async {
    try {
      return await call();
    } on VibePickerException catch (error) {
      AppLogger.warning('VIBE picker failed: $error');
      if (identical(picker, _picker)) {
        _close();
      }

      throw const _VibeSessionLost();
    }
  }

  VibePicks _answer(VibePicker picker, VibeChoice? choice) {
    // No song left to choose, or a session ended while the picker worked: a new session takes over.
    if (choice == null || !identical(picker, _picker)) {
      throw const _VibeSessionLost();
    }

    _step++;

    return _picks(choice);
  }

  VibePicks _picks(VibeChoice choice) {
    final tracks = _catalogue!.tracks;
    final afterFinish = choice.afterFinish;

    return VibePicks(
      sessionId: _sessionId!,
      step: _step,
      pick: tracks[choice.current],
      afterFinish: afterFinish == null ? null : tracks[afterFinish],
    );
  }

  Future<VibeDeviceCatalogue> _readCatalogue() async {
    final vectors = await _host._offlineDownloadManager.readVibeVectors();
    final catalogue = VibeDeviceCatalogue.of(_host.offlineTracks, vectors);
    _ready = catalogue.playable;

    return catalogue;
  }

  void _close() {
    final picker = _picker;
    _picker = null;
    _sessionId = null;
    _catalogue = null;
    if (picker != null) {
      unawaited(picker.close().catchError((Object error) => AppLogger.debug('VIBE picker cleanup failed: $error')));
    }
  }
}
