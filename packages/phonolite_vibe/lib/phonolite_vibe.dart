/// VIBE shuffle over the songs downloaded to a device, picked by the same Rust picker as a server's VIBE sessions.
library;

import 'dart:convert';
import 'dart:ffi' as ffi;
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

/// Numbers in one song's vectors: the opening vector and then the body vector, each number 127 times its value.
const int vibeVectorLength = 144;

/// One song a picker may choose.
final class VibeSong {
  final String id;
  final Int8List vectors;

  /// The song's length, when known. Only songs between one and twelve minutes long, or of unknown length, are chosen.
  final Duration? length;

  /// Credited artists. Songs that share one are spaced apart.
  final List<String> artistIds;

  VibeSong({required this.id, required this.vectors, this.length, this.artistIds = const []}) {
    if (vectors.length != vibeVectorLength) {
      throw ArgumentError.value(vectors.length, 'vectors', 'must hold $vibeVectorLength numbers');
    }
  }
}

/// How the song a picker chose ended.
enum VibeEnding {
  /// It played to its end by itself.
  finished,

  /// It played to its end on repeat at least once more before playback moved on.
  repeated,

  /// The listener moved on after the time heard.
  skipped,
}

/// A picker's answer, as positions in the songs it started from: the song to play now, and the song after it if that
/// one plays through.
final class VibeChoice {
  final int current;
  final int? afterFinish;

  const VibeChoice(this.current, this.afterFinish);
}

/// One listening session over a fixed set of songs.
///
/// Calls run one at a time, in the order they are made. After [close], calls fail with a [StateError].
abstract interface class VibePicker {
  /// The latest answer.
  VibeChoice get choice;

  /// Hears how the current song ended, with the time heard and whether the listener likes it, and chooses the next
  /// song. A finished song is followed by [VibeChoice.afterFinish]. Null when no song is left to choose.
  Future<VibeChoice?> next(VibeEnding ending, {required Duration heard, required bool liked});

  /// Starts again from the song with ID [songId], which the listener tapped and which plays now, and chooses the song
  /// after it. Null when no song is left to choose.
  Future<VibeChoice?> restart(String songId);

  /// Ends the session and releases it, after the calls already made.
  Future<void> close();
}

/// Starts a picker over [songs] after the song with ID [startId], which seeds the taste. Completes with null when no
/// song can be chosen.
typedef VibePickerStarter = Future<VibePicker?> Function(List<VibeSong> songs, {String? startId, required int seed});

/// The native picker could not be loaded or failed a call.
final class VibePickerException implements Exception {
  final String message;

  const VibePickerException(this.message);

  @override
  String toString() => 'VibePickerException: $message';
}

/// A [VibePicker] backed by the native picker. Each call runs on a short-lived background isolate, since choosing over
/// a large library takes tens of milliseconds. An instance dropped without [close] is released by a finalizer.
final class NativeVibePicker implements VibePicker, ffi.Finalizable {
  static final _finalizer = ffi.NativeFinalizer(_bindings.playerFreePointer.cast());

  final int _address;
  VibeChoice _choice;
  Future<void> _pending = Future.value();
  bool _closed = false;
  bool _faulted = false;

  NativeVibePicker._(this._address, this._choice) {
    _finalizer.attach(this, ffi.Pointer.fromAddress(_address), detach: this);
  }

  /// A [VibePickerStarter] for the native picker. Song IDs must be unique.
  static Future<VibePicker?> start(List<VibeSong> songs, {String? startId, required int seed}) async {
    final ids = <String>{};
    for (final song in songs) {
      if (!ids.add(song.id)) {
        throw ArgumentError.value(song.id, 'songs', 'repeats a song ID');
      }
    }

    final started = await _startInBackground(songs, startId, seed);
    if (started == null) {
      return null;
    }

    return NativeVibePicker._(started.address, started.choice);
  }

  @override
  VibeChoice get choice => _choice;

  @override
  Future<VibeChoice?> next(VibeEnding ending, {required Duration heard, required bool liked}) {
    final heardMs = heard.isNegative ? 0 : heard.inMilliseconds;
    final address = _address;

    return _serial(() => _nextInBackground(address, ending.index, heardMs, liked));
  }

  @override
  Future<VibeChoice?> restart(String songId) {
    final address = _address;

    return _serial(() => _restartInBackground(address, songId));
  }

  @override
  Future<void> close() async {
    if (_closed) {
      return _pending;
    }

    _closed = true;
    await _pending;
    _finalizer.detach(this);
    _bindings.freePlayer(ffi.Pointer.fromAddress(_address));
  }

  /// Runs [call] after the calls before it, and keeps its answer. A call the native picker rejects leaves the picker
  /// unusable: the calls after it fail too, until it is closed.
  Future<VibeChoice?> _serial(Future<VibeChoice?> Function() call) {
    if (_closed) {
      return Future.error(StateError('VIBE picker closed'));
    }

    final result = _pending.then((_) async {
      if (_faulted) {
        throw const VibePickerException('an earlier call failed');
      }

      try {
        final choice = await call();
        if (choice != null) {
          _choice = choice;
        }

        return choice;
      } on VibePickerException {
        _faulted = true;
        rethrow;
      }
    });
    // A failed call fails its own caller; the calls after it still run.
    _pending = result.then<void>((_) {}, onError: (Object _) {});

    return result;
  }
}

// Isolate.run sends its closure's captured variables to the new isolate. Closures made in these top-level functions
// capture only their arguments, never a picker, whose pending Future cannot be sent.

Future<({int address, VibeChoice choice})?> _startInBackground(List<VibeSong> songs, String? startId, int seed) =>
    Isolate.run(() => _startIn(songs, startId, seed));

Future<VibeChoice?> _nextInBackground(int address, int ending, int heardMs, bool liked) =>
    Isolate.run(() => _nextIn(address, ending, heardMs, liked));

Future<VibeChoice?> _restartInBackground(int address, String songId) => Isolate.run(() => _restartIn(address, songId));

// The functions below run on background isolates, each with its own bindings.

({int address, VibeChoice choice})? _startIn(List<VibeSong> songs, String? startId, int seed) {
  final bindings = _bindings;
  final catalogue = bindings.catalogueNew();
  if (catalogue == ffi.nullptr) {
    throw const VibePickerException('could not create a catalogue');
  }

  try {
    return using((arena) {
      final vectors = arena<ffi.Int8>(vibeVectorLength);
      for (final song in songs) {
        vectors.asTypedList(vibeVectorLength).setAll(0, song.vectors);
        final id = _utf8(song.id, arena);
        final seconds = (song.length?.inMicroseconds ?? 0) / Duration.microsecondsPerSecond;
        if (bindings.catalogueAdd(catalogue, id.bytes, id.length, vectors, seconds) < 0) {
          throw VibePickerException('could not add song ${song.id}');
        }

        for (final artist in song.artistIds) {
          final name = _utf8(artist, arena);
          bindings.catalogueAddArtist(catalogue, name.bytes, name.length);
        }
      }

      final start = startId == null ? null : _utf8(startId, arena);
      final player = bindings.playerStart(catalogue, start?.bytes ?? ffi.nullptr, start?.length ?? 0, seed);
      if (player == ffi.nullptr) {
        return null;
      }

      return (address: player.address, choice: _choiceOf(bindings, player)!);
    });
  } finally {
    bindings.catalogueFree(catalogue);
  }
}

VibeChoice? _nextIn(int address, int ending, int heardMs, bool liked) {
  final bindings = _bindings;
  final player = ffi.Pointer<ffi.Void>.fromAddress(address);

  return _answer(bindings, player, bindings.playerNext(player, ending, heardMs, liked ? 1 : 0));
}

VibeChoice? _restartIn(int address, String songId) {
  final bindings = _bindings;
  final player = ffi.Pointer<ffi.Void>.fromAddress(address);

  return using((arena) {
    final id = _utf8(songId, arena);

    return _answer(bindings, player, bindings.playerRestart(player, id.bytes, id.length));
  });
}

/// The player's choice after a call that returned [status]: 1 when it chose a song, 0 when none was left.
VibeChoice? _answer(_Bindings bindings, ffi.Pointer<ffi.Void> player, int status) {
  if (status < 0) {
    throw const VibePickerException('the picker rejected the call');
  }

  return status == 0 ? null : _choiceOf(bindings, player);
}

VibeChoice? _choiceOf(_Bindings bindings, ffi.Pointer<ffi.Void> player) {
  final current = bindings.playerCurrent(player);
  if (current < 0) {
    return null;
  }

  final afterFinish = bindings.playerAfterFinish(player);

  return VibeChoice(current, afterFinish < 0 ? null : afterFinish);
}

({ffi.Pointer<ffi.Uint8> bytes, int length}) _utf8(String text, Arena arena) {
  final encoded = utf8.encode(text);
  // Allocating at least one byte keeps the pointer valid for an empty string.
  final bytes = arena<ffi.Uint8>(encoded.isEmpty ? 1 : encoded.length);
  bytes.asTypedList(encoded.length).setAll(0, encoded);

  return (bytes: bytes, length: encoded.length);
}

// Each isolate looks the library up once, on first use.
final _Bindings _bindings = _Bindings(_loadLibrary());

ffi.DynamicLibrary _loadLibrary() {
  final override = Platform.environment['PHONOLITE_VIBE_LIBRARY'];
  if (override != null && override.isNotEmpty) {
    return ffi.DynamicLibrary.open(override);
  }
  if (Platform.isIOS || Platform.isMacOS) {
    final exec = File(Platform.resolvedExecutable);
    final frameworkPath = Platform.isMacOS
        ? '${exec.parent.parent.path}/Frameworks/phonolite_vibe.framework/phonolite_vibe'
        : '${exec.parent.path}/Frameworks/phonolite_vibe.framework/phonolite_vibe';
    if (File(frameworkPath).existsSync()) {
      return ffi.DynamicLibrary.open(frameworkPath);
    }
    // The CocoaPods integration links a static archive into the app (always on iOS; on macOS when the build hook's
    // framework is absent), so the symbols may be in the process itself.
    final process = ffi.DynamicLibrary.process();
    if (!process.providesSymbol('phonolite_vibe_player_start')) {
      throw VibePickerException(
        'phonolite_vibe native library not found: expected $frameworkPath or statically linked symbols',
      );
    }
    return process;
  }
  if (Platform.isAndroid || Platform.isLinux) {
    return ffi.DynamicLibrary.open('libphonolite_vibe.so');
  }
  if (Platform.isWindows) {
    return ffi.DynamicLibrary.open('phonolite_vibe.dll');
  }
  throw const VibePickerException('unsupported platform');
}

typedef _CatalogueNewNative = ffi.Pointer<ffi.Void> Function();
typedef _CatalogueAddNative =
    ffi.Int64 Function(ffi.Pointer<ffi.Void>, ffi.Pointer<ffi.Uint8>, ffi.Size, ffi.Pointer<ffi.Int8>, ffi.Double);
typedef _CatalogueAdd = int Function(ffi.Pointer<ffi.Void>, ffi.Pointer<ffi.Uint8>, int, ffi.Pointer<ffi.Int8>, double);
typedef _AddTextNative = ffi.Int32 Function(ffi.Pointer<ffi.Void>, ffi.Pointer<ffi.Uint8>, ffi.Size);
typedef _AddText = int Function(ffi.Pointer<ffi.Void>, ffi.Pointer<ffi.Uint8>, int);
typedef _FreeNative = ffi.Void Function(ffi.Pointer<ffi.Void>);
typedef _Free = void Function(ffi.Pointer<ffi.Void>);
typedef _PlayerStartNative =
    ffi.Pointer<ffi.Void> Function(ffi.Pointer<ffi.Void>, ffi.Pointer<ffi.Uint8>, ffi.Size, ffi.Uint64);
typedef _PlayerStart = ffi.Pointer<ffi.Void> Function(ffi.Pointer<ffi.Void>, ffi.Pointer<ffi.Uint8>, int, int);
typedef _PositionNative = ffi.Int64 Function(ffi.Pointer<ffi.Void>);
typedef _Position = int Function(ffi.Pointer<ffi.Void>);
typedef _PlayerNextNative = ffi.Int32 Function(ffi.Pointer<ffi.Void>, ffi.Int32, ffi.Uint64, ffi.Int32);
typedef _PlayerNext = int Function(ffi.Pointer<ffi.Void>, int, int, int);

final class _Bindings {
  final ffi.Pointer<ffi.Void> Function() catalogueNew;
  final _CatalogueAdd catalogueAdd;
  final _AddText catalogueAddArtist;
  final _Free catalogueFree;
  final _PlayerStart playerStart;
  final _Position playerCurrent;
  final _Position playerAfterFinish;
  final _PlayerNext playerNext;
  final _AddText playerRestart;
  final ffi.Pointer<ffi.NativeFunction<_FreeNative>> playerFreePointer;

  _Bindings(ffi.DynamicLibrary library)
    : catalogueNew = library.lookupFunction<_CatalogueNewNative, ffi.Pointer<ffi.Void> Function()>(
        'phonolite_vibe_catalogue_new',
      ),
      catalogueAdd = library.lookupFunction<_CatalogueAddNative, _CatalogueAdd>('phonolite_vibe_catalogue_add'),
      catalogueAddArtist = library.lookupFunction<_AddTextNative, _AddText>('phonolite_vibe_catalogue_add_artist'),
      catalogueFree = library.lookupFunction<_FreeNative, _Free>('phonolite_vibe_catalogue_free'),
      playerStart = library.lookupFunction<_PlayerStartNative, _PlayerStart>('phonolite_vibe_player_start'),
      playerCurrent = library.lookupFunction<_PositionNative, _Position>('phonolite_vibe_player_current'),
      playerAfterFinish = library.lookupFunction<_PositionNative, _Position>('phonolite_vibe_player_after_finish'),
      playerNext = library.lookupFunction<_PlayerNextNative, _PlayerNext>('phonolite_vibe_player_next'),
      playerRestart = library.lookupFunction<_AddTextNative, _AddText>('phonolite_vibe_player_restart'),
      playerFreePointer = library.lookup<ffi.NativeFunction<_FreeNative>>('phonolite_vibe_player_free');

  void freePlayer(ffi.Pointer<ffi.Void> player) => playerFreePointer.asFunction<_Free>()(player);
}
