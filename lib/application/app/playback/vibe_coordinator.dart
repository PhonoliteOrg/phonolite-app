part of '../app_controller.dart';

/// The song gapless playback may prepare after the playing VIBE song, and the deck state it was read from.
typedef _VibeSuccessor = ({VibeShuffleDeck deck, int revision, Track track, VibeMove move});

/// Plays VIBE shuffle from a session on the server when streaming, or on the device over downloaded songs. The
/// session picks each next song from how the listener treated the songs before it; this coordinator tells it how each
/// judged song ended, keeps the songs played for Previous, and offers the song the session prepared for gapless
/// playback.
///
/// Requests about the session run one at a time, since each carries the step of the answer before it.
class _VibeCoordinator {
  /// After a session failed to start, background callers wait this long before they try again.
  static const _retryDelay = Duration(seconds: 30);

  final AppController _host;
  final _VibeBackend _server;
  final _DeviceVibeBackend _device;
  final _requests = RequestGeneration();
  final _actions = SerialActionQueue();

  /// Time the playing song was heard, which does not grow while paused or loading or when seeking forward.
  final _heard = Stopwatch();
  VibeShuffleDeck? _deck;

  /// The backend that started [_deck], and its revision then.
  _VibeBackend? _deckBackend;
  int _deckRevision = 0;
  String? _heardTrackId;
  DateTime? _startFailedAt;

  _VibeCoordinator(this._host, VibePickerStarter startPicker)
    : _server = _ServerVibeBackend(_host),
      _device = _DeviceVibeBackend(_host, startPicker);

  /// The backend for the selected shuffle scope.
  _VibeBackend get _backend => _host._playbackState.shuffleScope == ActionScope.local ? _device : _server;

  bool get _selected => _host._playbackState.shuffleMode == ShuffleMode.vibe;

  VibeShuffleDeck? get deck => _deck;

  /// Whether the downloaded songs were enough for VIBE when last checked.
  bool get deviceReady => _device.ready;

  /// Checks whether the downloaded songs are enough for VIBE now.
  Future<bool> refreshDevice() => _device.refresh();

  /// Ends the session, for a change of shuffle mode or scope, or a queue that is not VIBE.
  void clear() {
    _requests.advance();
    _startFailedAt = null;
    final deck = _deck;
    final backend = _deckBackend;
    _deck = null;
    _deckBackend = null;
    if (deck != null && backend != null) {
      backend.end(deck.sessionId, _deckRevision);
    }
  }

  /// Starts VIBE from [startTrackId], which the listener tapped, or from nothing when it is null. A tapped song plays
  /// now when [play] is true and the session picks the songs after it; with no song, the first pick plays.
  Future<void> start({String? startTrackId, bool play = true}) => _serial((backend, isCurrent) async {
    if (startTrackId == null) {
      // Without a tap, a session prepared in the background follows the playing song.
      return _create(backend, play ? null : _host._playbackState.track, play: play, isCurrent: isCurrent);
    }

    final playing = _host._playbackState.track;
    final tapped = playing != null && backend.idOf(playing) == startTrackId
        ? playing
        : await backend.tapped(startTrackId);
    if (!isCurrent()) {
      return false;
    }

    final deck = _deck;
    if (deck != null) {
      try {
        final picks = await backend.restart(deck.sessionId, step: deck.step, trackId: startTrackId);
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
      } on _VibeSessionLost {
        // A new session starts from the tapped song.
      }
    }

    return _create(backend, tapped, play: play, isCurrent: isCurrent);
  });

  /// Makes sure a session exists. Without one, it starts from the playing song, and with [play] moves on to the
  /// session's first pick; with no song playing, the first pick plays.
  Future<bool> ensure({required bool play}) async {
    if (_deck != null) {
      if (!play || _host._playbackState.track != null) {
        return true;
      }

      return _serial((_, isCurrent) async {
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

    return _serial((backend, isCurrent) async {
      if (_deck != null) {
        return true;
      }

      if (!await _create(backend, playing, play: false, isCurrent: isCurrent)) {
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
  Future<void> next({required bool finished}) => _serial((backend, isCurrent) async {
    var deck = _deck;
    if (deck == null) {
      final playing = _host._playbackState.track;
      if (!await _create(backend, playing, play: playing == null, isCurrent: isCurrent) || playing == null) {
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
    final report = _report(backend, live, outcome);
    final VibePicks picks;
    try {
      picks = await backend.report(deck.sessionId, step: deck.step, report: report);
    } on _VibeSessionLost {
      if (!isCurrent() || !identical(_deck, deck)) {
        rethrow;
      }

      // A new session goes on from the last song the listener kept, or from the one before a skip.
      final from = outcome != VibeOutcome.skipped
          ? live
          : deck.position > 0
          ? deck.tracks[deck.position - 1]
          : null;
      final replacement = await _replace(backend, from, isCurrent);
      if (replacement == null || !identical(_deck, deck)) {
        return false;
      }

      _adopt(backend, deck.continuedBy(replacement));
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
  Future<void> previous() => _serial((_, isCurrent) async {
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
    final backend = _deckBackend;
    if (finished != null && backend != null) {
      unawaited(_reportFinished(backend, deck, finished));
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

  Future<void> _reportFinished(_VibeBackend backend, VibeShuffleDeck deck, Track finished) async {
    final report = _report(backend, finished, VibeOutcome.finished);
    try {
      await _serial((_, isCurrent) async {
        if (!identical(_deck, deck)) {
          return false;
        }

        try {
          final picks = await backend.report(deck.sessionId, step: deck.step, report: report);
          if (!isCurrent() || !identical(_deck, deck)) {
            return false;
          }

          if (deck.confirmFinished(picks)) {
            _host._gaplessCoordinator.prepare();

            return true;
          }
        } on _VibeSessionLost {
          if (!isCurrent() || !identical(_deck, deck)) {
            rethrow;
          }

          final replacement = await _replace(backend, deck.live, isCurrent);
          if (replacement == null || !identical(_deck, deck)) {
            return false;
          }

          _adopt(backend, deck.continuedAfterLive(replacement));
          _host._gaplessCoordinator.prepare();

          return true;
        }

        // The session went on with another song than the one playing; it starts over from the playing song.
        final picks = await backend.restart(deck.sessionId, step: deck.step, trackId: backend.idOf(deck.live));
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
  Future<bool> _create(
    _VibeBackend backend,
    Track? from, {
    required bool play,
    required bool Function() isCurrent,
  }) async {
    final revision = backend.revision;
    final VibePicks picks;
    try {
      picks = await backend.create(from);
    } on _VibeUnavailable catch (error) {
      if (isCurrent()) {
        _startFailed(backend, error);
      }

      return false;
    } on Object catch (error) {
      // VIBE stays on, so the next play tries again.
      if (isCurrent()) {
        _startFailedAt = DateTime.now();
        _host._pushMessage("VIBE shuffle didn't start: $error", level: LogLevel.warning);
      }

      return false;
    }

    if (!isCurrent()) {
      backend.end(picks.sessionId, revision);

      return false;
    }

    _adopt(backend, from == null ? VibeShuffleDeck.starting(picks) : VibeShuffleDeck.following(from, picks));
    if (play) {
      await _host._playCurrent();
    } else {
      _host._gaplessCoordinator.prepare();
    }

    return true;
  }

  /// Starts a session to replace one the backend no longer has. Returns null when VIBE is no longer available.
  Future<VibePicks?> _replace(_VibeBackend backend, Track? from, bool Function() isCurrent) async {
    try {
      final picks = await backend.create(from);
      if (isCurrent()) {
        return picks;
      }

      backend.end(picks.sessionId, backend.revision);

      return null;
    } on _VibeUnavailable catch (error) {
      if (isCurrent()) {
        _startFailed(backend, error);
      }

      return null;
    } on Object {
      if (!isCurrent()) {
        return null;
      }

      _startFailedAt = DateTime.now();
      rethrow;
    }
  }

  /// Ends VIBE in the backend's scope, which cannot play it now.
  void _startFailed(_VibeBackend backend, _VibeUnavailable error) {
    _startFailedAt = DateTime.now();
    _host._pushMessage(error.message, level: LogLevel.warning);
    _host.updateShuffleMode(ShuffleMode.off, scope: backend.scope);
  }

  /// Makes [deck] the session in play and installs its songs as the queue.
  void _adopt(_VibeBackend backend, VibeShuffleDeck deck) {
    _deck = deck;
    _deckBackend = backend;
    _deckRevision = backend.revision;
    _startFailedAt = null;
    final source = PlaybackSourceContext(kind: 'standalone');
    _host._setQueue(
      deck.tracks,
      queueSource: backend.queueSource,
      offlineQueueSource: backend.offlineQueueSource,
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

  VibeReport _report(_VibeBackend backend, Track track, VibeOutcome outcome) {
    final heard = _heardTrackId == track.id ? _heard.elapsed : Duration.zero;
    final playing = _host._playbackState.track;
    final liked = playing?.id == track.id ? playing!.liked : backend.liked(track);

    return VibeReport(trackId: backend.idOf(track), outcome: outcome, heard: heard, liked: liked);
  }

  /// Runs [action] after the requests before it, with the backend for the scope selected now. It stops applying once
  /// the session is cleared, VIBE or the scope changes, or the backend's revision moves on.
  Future<bool> _serial(Future<bool> Function(_VibeBackend backend, bool Function() isCurrent) action) async {
    final request = _requests.current;
    final backend = _backend;
    final revision = backend.revision;

    bool isCurrent() =>
        _requests.isCurrent(request) && _selected && identical(_backend, backend) && backend.isCurrent(revision);

    var result = false;
    await _actions.add(() async {
      if (isCurrent()) {
        result = await action(backend, isCurrent);
      }
    });

    return result;
  }
}
