part of '../app_controller.dart';

/// The song gapless playback may prepare after the playing VIBE song, and the deck state it was read from.
typedef _VibeSuccessor = ({VibeShuffleDeck deck, int revision, Track track, VibeMove move});

/// Plays VIBE shuffle from a server session. The session picks each next song from how the listener treated the
/// songs before it; this coordinator tells it how each judged song ended, keeps the songs played for Previous, and
/// offers the song the session prepared for gapless playback.
///
/// Requests about the session run one at a time, since each carries the step of the answer before it.
class _VibeCoordinator {
  /// After a session failed to start, background callers wait this long before they try again.
  static const _retryDelay = Duration(seconds: 30);

  final AppController _host;
  final _requests = RequestGeneration();
  final _actions = SerialActionQueue();

  /// Time the playing song was heard, which does not grow while paused or loading or when seeking forward.
  final _heard = Stopwatch();
  VibeShuffleDeck? _deck;
  int? _deckSession;
  String? _heardTrackId;
  DateTime? _startFailedAt;

  _VibeCoordinator(this._host);

  String get _clientId => _host._shuffleCoordinator._serverClientId;

  bool get _selected =>
      _host._playbackState.shuffleMode == ShuffleMode.vibe && _host._playbackState.shuffleScope == ActionScope.server;

  VibeShuffleDeck? get deck => _deck;

  /// Ends the session, for a change of shuffle mode or a queue that is not VIBE.
  void clear() {
    _requests.advance();
    _startFailedAt = null;
    final deck = _deck;
    final session = _deckSession;
    _deck = null;
    _deckSession = null;
    if (deck != null) {
      _end(deck.sessionId, session);
    }
  }

  /// Starts VIBE from [startTrackId], which the listener tapped, or from nothing when it is null. A tapped song plays
  /// now when [play] is true and the session picks the songs after it; with no song, the first pick plays.
  Future<void> start({String? startTrackId, bool play = true}) => _serial((isCurrent) async {
    if (startTrackId == null) {
      // Without a tap, a session prepared in the background follows the playing song.
      return _create(play ? null : _host._playbackState.track, play: play, isCurrent: isCurrent);
    }

    final playing = _host._playbackState.track;
    final tapped = playing != null && _serverId(playing) == startTrackId
        ? playing
        : await _host.connection.fetchTrackById(startTrackId);
    if (!isCurrent()) {
      return false;
    }

    final deck = _deck;
    if (deck != null) {
      try {
        final picks = await _host.connection.restartVibeSession(
          deck.sessionId,
          clientId: _clientId,
          step: deck.step,
          trackId: startTrackId,
        );
        if (!isCurrent() || !identical(_deck, deck)) {
          return false;
        }

        deck.restartFrom(tapped, picks);
        _show(deck);
        if (play) {
          await _host._playCurrent();
        } else {
          _host._gaplessCoordinator.prepare();
        }

        return true;
      } on ApiException catch (error) {
        if (!_sessionLost(error)) {
          rethrow;
        }
      }
    }

    return _create(tapped, play: play, isCurrent: isCurrent);
  });

  /// Makes sure a session exists. Without one, it starts from the playing song, and with [play] moves on to the
  /// session's first pick; with no song playing, the first pick plays.
  Future<bool> ensure({required bool play}) async {
    if (_deck != null) {
      if (!play || _host._playbackState.track != null) {
        return true;
      }

      return _serial((isCurrent) async {
        final deck = _deck;
        if (deck == null) {
          return false;
        }

        _show(deck);
        await _host._playCurrent();

        return true;
      });
    }

    final failedAt = _startFailedAt;
    if (!play && failedAt != null && DateTime.now().difference(failedAt) < _retryDelay) {
      return false;
    }

    final playing = _host._playbackState.track;
    if (playing == null && !play) {
      return false;
    }

    return _serial((isCurrent) async {
      if (_deck != null) {
        return true;
      }

      if (!await _create(playing, play: false, isCurrent: isCurrent)) {
        return false;
      }

      final deck = _deck!;
      if (play) {
        if (playing != null) {
          deck.advance(VibeMove.upcoming);
          _show(deck);
        }

        await _host._playCurrent();
      }

      return true;
    });
  }

  /// Moves to the next song. At the live song the session hears how it ended: [finished] when it played to its end
  /// by itself, otherwise a repeat or a skip after the time heard.
  Future<void> next({required bool finished}) => _serial((isCurrent) async {
    var deck = _deck;
    if (deck == null) {
      final playing = _host._playbackState.track;
      if (!await _create(playing, play: playing == null, isCurrent: isCurrent) || playing == null) {
        return false;
      }

      deck = _deck!;
    }

    final successor = deck.successor;
    if (successor != null && successor.move != VibeMove.afterFinish) {
      deck.advance(successor.move);
      _show(deck);
      await _host._playCurrent();

      return true;
    }

    final live = deck.live;
    final outcome = finished
        ? VibeOutcome.finished
        : deck.liveLooped
        ? VibeOutcome.repeated
        : VibeOutcome.skipped;
    final report = _report(live, outcome);
    final VibePicks picks;
    try {
      picks = await _host.connection.reportVibeSong(
        deck.sessionId,
        clientId: _clientId,
        step: deck.step,
        report: report,
      );
    } on ApiException catch (error) {
      if (!_sessionLost(error) || !isCurrent() || !identical(_deck, deck)) {
        rethrow;
      }

      // A new session goes on from the last song the listener kept, or from the one before a skip.
      final from = outcome != VibeOutcome.skipped
          ? live
          : deck.position > 0
          ? deck.tracks[deck.position - 1]
          : null;
      final replacement = await _replace(from, isCurrent);
      if (replacement == null || !identical(_deck, deck)) {
        return false;
      }

      _adopt(deck.continuedBy(replacement));
      await _host._playCurrent();

      return true;
    }

    if (!isCurrent() || !identical(_deck, deck)) {
      return false;
    }

    deck.playNext(picks);
    _show(deck);
    await _host._playCurrent();

    return true;
  });

  /// Moves back to the song played before. At the first song, that song starts again.
  Future<void> previous() => _serial((isCurrent) async {
    final deck = _deck;
    if (deck != null && deck.back()) {
      _show(deck);
    }

    await _host._playCurrent();

    return true;
  });

  /// The song gapless playback can prepare after the playing one without waiting for the server.
  _VibeSuccessor? successor() {
    final deck = _deck;
    final next = deck?.successor;
    if (deck == null || next == null) {
      return null;
    }

    return (deck: deck, revision: deck.revision, track: next.track, move: next.move);
  }

  /// Follows a gapless transition to the song [successor] offered. A live song that played through is reported
  /// finished in the background; the answer confirms the song already playing and offers the one after it.
  void advancedGaplessly(VibeShuffleDeck deck, VibeMove move) {
    final finished = deck.advance(move);
    _show(deck);
    if (finished != null) {
      unawaited(_reportFinished(deck, finished));
    }
  }

  /// Notes that the playing song ended and started again on repeat, which the session hears as a repeat.
  void repeated(String trackId) {
    final deck = _deck;
    if (deck != null && deck.current.id == trackId) {
      deck.looped();
    }
  }

  /// Follows playback state so the time heard counts only while the song actually plays.
  void playbackChanged(PlaybackState state) {
    final id = state.track?.id;
    if (id != _heardTrackId) {
      _heardTrackId = id;
      _heard
        ..stop()
        ..reset();
    }

    final playing = id != null && state.isPlaying && !state.isLoading;
    if (playing && !_heard.isRunning) {
      _heard.start();
    } else if (!playing && _heard.isRunning) {
      _heard.stop();
    }
  }

  Future<void> _reportFinished(VibeShuffleDeck deck, Track finished) async {
    final report = _report(finished, VibeOutcome.finished);
    try {
      await _serial((isCurrent) async {
        if (!identical(_deck, deck)) {
          return false;
        }

        try {
          final picks = await _host.connection.reportVibeSong(
            deck.sessionId,
            clientId: _clientId,
            step: deck.step,
            report: report,
          );
          if (!isCurrent() || !identical(_deck, deck)) {
            return false;
          }

          if (deck.confirmFinished(picks)) {
            _host._gaplessCoordinator.prepare();

            return true;
          }
        } on ApiException catch (error) {
          if (!_sessionLost(error) || !isCurrent() || !identical(_deck, deck)) {
            rethrow;
          }

          final replacement = await _replace(deck.live, isCurrent);
          if (replacement == null || !identical(_deck, deck)) {
            return false;
          }

          _adopt(deck.continuedAfterLive(replacement));
          _host._gaplessCoordinator.prepare();

          return true;
        }

        // The session went on with another song than the one playing; it starts over from the playing song.
        final picks = await _host.connection.restartVibeSession(
          deck.sessionId,
          clientId: _clientId,
          step: deck.step,
          trackId: _serverId(deck.live),
        );
        if (!isCurrent() || !identical(_deck, deck)) {
          return false;
        }

        deck.followLive(picks);
        _host._gaplessCoordinator.prepare();

        return true;
      });
    } on Object catch (error) {
      _host._pushMessage('VIBE report deferred: $error', level: LogLevel.debug);
    }
  }

  /// Starts a session from [from], or from nothing, and shows it as the queue. With [play] the session's first
  /// song plays: [from] when given, otherwise the first pick.
  Future<bool> _create(Track? from, {required bool play, required bool Function() isCurrent}) async {
    final VibePicks picks;
    try {
      picks = await _host.connection.createVibeSession(
        clientId: _clientId,
        startTrackId: from == null ? null : _serverId(from),
      );
    } on ApiException catch (error) {
      if (isCurrent()) {
        _startFailed(error);
      }

      if (error.statusCode == 409) {
        return false;
      }

      rethrow;
    } on Object {
      if (isCurrent()) {
        _startFailedAt = DateTime.now();
      }

      rethrow;
    }

    if (!isCurrent()) {
      _end(picks.sessionId, _host.connection.sessionRevision);

      return false;
    }

    _adopt(from == null ? VibeShuffleDeck.starting(picks) : VibeShuffleDeck.following(from, picks));
    if (play) {
      await _host._playCurrent();
    } else {
      _host._gaplessCoordinator.prepare();
    }

    return true;
  }

  /// Starts a session to replace one the server no longer has. Returns null when VIBE is no longer available.
  Future<VibePicks?> _replace(Track? from, bool Function() isCurrent) async {
    try {
      final picks = await _host.connection.createVibeSession(
        clientId: _clientId,
        startTrackId: from == null ? null : _serverId(from),
      );

      return isCurrent() ? picks : null;
    } on ApiException catch (error) {
      if (!isCurrent()) {
        return null;
      }

      _startFailed(error);
      if (error.statusCode == 409) {
        return null;
      }

      rethrow;
    }
  }

  void _startFailed(ApiException error) {
    _startFailedAt = DateTime.now();
    if (error.statusCode == 409) {
      // The server answers 409 to new sessions only while an administrator has VIBE turned off.
      _host._pushMessage('VIBE shuffle is turned off on this server', level: LogLevel.warning);
      _host.updateShuffleMode(ShuffleMode.off, scope: ActionScope.server);
    }
  }

  /// Makes [deck] the session in play and installs its songs as the queue.
  void _adopt(VibeShuffleDeck deck) {
    _deck = deck;
    _deckSession = _host.connection.sessionRevision;
    _startFailedAt = null;
    final source = PlaybackSourceContext(kind: 'standalone');
    _host._setQueue(
      deck.tracks,
      queueSource: PlaybackQueueSource.none,
      preserveServerShuffle: true,
      sourceContext: source,
    );
    _host._resumeCoordinator._shuffleContext = source;
    _show(deck);
  }

  /// Shows the deck's songs as the queue, keeping metadata that loaded for songs already queued.
  void _show(VibeShuffleDeck deck) {
    final loaded = {for (final track in _host._playQueue) track.id: track};
    _host._playQueue = _host._normalizeQueueTracks(deck.tracks.map((track) => loaded[track.id] ?? track).toList());
    _host._playIndex = deck.position;
  }

  VibeReport _report(Track track, VibeOutcome outcome) {
    final heard = _heardTrackId == track.id ? _heard.elapsed : Duration.zero;
    final playing = _host._playbackState.track;
    final liked = playing?.id == track.id ? playing!.liked : _host.connection.projectServerTrack(track).liked;

    return VibeReport(trackId: _serverId(track), outcome: outcome, heard: heard, liked: liked);
  }

  Future<bool> _serial(Future<bool> Function(bool Function() isCurrent) action) async {
    final request = _requests.current;
    final revision = _host.connection.sessionRevision;

    bool isCurrent() =>
        _requests.isCurrent(request) && _host._sessionCoordinator._isServerSessionCurrent(revision) && _selected;

    var result = false;
    await _actions.add(() async {
      if (isCurrent()) {
        result = await action(isCurrent);
      }
    });

    return result;
  }

  void _end(String sessionId, int? session) {
    if (session == null || session != _host.connection.sessionRevision || !_host.connection.hasCredential) {
      return;
    }

    unawaited(
      _host.connection
          .endVibeSession(sessionId, clientId: _clientId)
          .catchError((Object error) => AppLogger.debug('VIBE session cleanup skipped: $error')),
    );
  }

  /// A session the server dropped answers 404, and one whose step moved on answers 409; both start over.
  static bool _sessionLost(ApiException error) => error.statusCode == 404 || error.statusCode == 409;

  static String _serverId(Track track) => track.serverTrackId ?? track.id;
}
