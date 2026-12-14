import 'package:phonolite_app/data/models/library/track.dart';
import 'package:phonolite_app/data/models/server/vibe_picks.dart';

/// How playback reaches the song after the playing one.
enum VibeMove {
  /// Forward through songs already played, after Previous. Nobody is told.
  replay,

  /// To the session's current song, which the server picked to follow a song it does not judge.
  upcoming,

  /// To the song the server offered for when the live song plays through, which a finished report then confirms.
  afterFinish,
}

/// One VIBE session as this device plays it: the songs played so far, where playback is among them, and what the
/// server picked next.
///
/// The last song played is the live song. The server judges it when it ends, unless it is a song the session started
/// from: a song that was playing when VIBE started, or one the listener tapped. Then the server's pick waits as the
/// upcoming song and plays next without a report.
class VibeShuffleDeck {
  /// Songs kept for Previous. Older songs drop from the front.
  static const historyLimit = 200;

  final String sessionId;
  final List<Track> _history = [];
  int _position = 0;
  int _step;
  Track? _upcoming;
  Track? _afterFinish;
  bool _looped = false;
  int _revision = 0;

  VibeShuffleDeck._(this.sessionId, this._step);

  /// A session started from [playing], which is the song playing now; the answer's pick follows it.
  factory VibeShuffleDeck.following(Track playing, VibePicks picks) {
    final deck = VibeShuffleDeck._(picks.sessionId, picks.step);
    deck._history.add(playing);
    deck._upcoming = picks.pick;
    deck._afterFinish = picks.afterFinish;

    return deck;
  }

  /// A session with no song to start from; the answer's pick plays now.
  factory VibeShuffleDeck.starting(VibePicks picks) {
    final deck = VibeShuffleDeck._(picks.sessionId, picks.step);
    deck._history.add(picks.pick);
    deck._afterFinish = picks.afterFinish;

    return deck;
  }

  /// A new session that continues this deck's songs: the songs played stay for Previous and [picks] plays now.
  VibeShuffleDeck continuedBy(VibePicks picks) {
    final deck = VibeShuffleDeck._(picks.sessionId, picks.step);
    deck._history.addAll(_history.take(_position + 1));
    deck._position = deck._history.length - 1;
    deck._push(picks.pick);
    deck._afterFinish = picks.afterFinish;

    return deck;
  }

  /// A new session that started from this deck's live song, which keeps playing; the answer's pick follows it.
  VibeShuffleDeck continuedAfterLive(VibePicks picks) {
    final deck = VibeShuffleDeck._(picks.sessionId, picks.step);
    deck._history.addAll(_history);
    deck._position = _position;
    deck._looped = _looped;
    deck.followLive(picks);

    return deck;
  }

  List<Track> get tracks => List.unmodifiable(_history);

  int get position => _position;

  /// The step the next request about this session carries.
  int get step => _step;

  /// Changes on every move and answer, so preparations made before it can tell they are stale.
  int get revision => _revision;

  Track get current => _history[_position];

  /// The last song played, which the session is waiting to hear about.
  Track get live => _history.last;

  bool get atLive => _position == _history.length - 1;

  /// Whether the server judges the live song when it ends. A song the session started from is not judged.
  bool get liveIsJudged => _upcoming == null;

  Track? get upcoming => _upcoming;

  Track? get afterFinish => _afterFinish;

  /// Whether the live song played to its end on repeat at least once.
  bool get liveLooped => _looped;

  /// The song after the playing one that needs no server answer, and how playback reaches it.
  ({Track track, VibeMove move})? get successor {
    if (!atLive) {
      return (track: _history[_position + 1], move: VibeMove.replay);
    }

    final upcoming = _upcoming;
    if (upcoming != null) {
      return (track: upcoming, move: VibeMove.upcoming);
    }

    final afterFinish = _afterFinish;

    return afterFinish == null ? null : (track: afterFinish, move: VibeMove.afterFinish);
  }

  /// Moves to the successor without asking the server, and returns the song that was live before when the move
  /// played the live song through to the song the server offered for that, so the caller can report it finished.
  /// Returns null for the other moves, which nobody is told about.
  Track? advance(VibeMove move) {
    switch (move) {
      case VibeMove.replay:
        if (atLive) {
          throw StateError('No played song follows the playing one');
        }

        _position++;
      case VibeMove.upcoming:
        final upcoming = _upcoming;
        if (!atLive || upcoming == null) {
          throw StateError('No upcoming song follows the playing one');
        }

        _upcoming = null;
        _push(upcoming);
      case VibeMove.afterFinish:
        final afterFinish = _afterFinish;
        if (!atLive || _upcoming != null || afterFinish == null) {
          throw StateError('No song follows the live song for when it plays through');
        }

        final finished = live;
        _afterFinish = null;
        _push(afterFinish);

        return finished;
    }

    _changed();

    return null;
  }

  /// Steps back to the song played before the playing one. Returns false at the first song.
  bool back() {
    if (_position == 0) {
      return false;
    }

    _position--;
    _changed();

    return true;
  }

  /// Adopts the answer to a report about the live song: its pick plays now.
  void playNext(VibePicks picks) {
    _requireSession(picks);
    _step = picks.step;
    _upcoming = null;
    _push(picks.pick);
    _afterFinish = picks.afterFinish;
  }

  /// Adopts the answer to a finished report sent after [advance] played the offered song. Returns false when the
  /// server picked a different song than the one already playing.
  bool confirmFinished(VibePicks picks) {
    _requireSession(picks);
    _step = picks.step;
    if (picks.pick.id != live.id) {
      return false;
    }

    _history[_history.length - 1] = picks.pick;
    _afterFinish = picks.afterFinish;
    _changed();

    return true;
  }

  /// Adopts the answer to a restart from [tapped], which plays now; the answer's pick follows it.
  void restartFrom(Track tapped, VibePicks picks) {
    _requireSession(picks);
    _step = picks.step;
    _history.removeRange(_position + 1, _history.length);
    _push(tapped);
    _upcoming = picks.pick;
    _afterFinish = picks.afterFinish;
  }

  /// Adopts the answer to a restart from the live song, which keeps playing; the answer's pick follows it.
  void followLive(VibePicks picks) {
    _requireSession(picks);
    _step = picks.step;
    _upcoming = picks.pick;
    _afterFinish = picks.afterFinish;
    _changed();
  }

  /// Notes that the live song played to its end and started again on repeat.
  void looped() {
    if (atLive) {
      _looped = true;
    }
  }

  void _push(Track track) {
    _history.add(track);
    if (_history.length > historyLimit) {
      _history.removeRange(0, _history.length - historyLimit);
    }

    _position = _history.length - 1;
    _looped = false;
    _changed();
  }

  void _requireSession(VibePicks picks) {
    if (picks.sessionId != sessionId) {
      throw StateError('The answer belongs to another VIBE session');
    }
  }

  void _changed() => _revision++;
}
