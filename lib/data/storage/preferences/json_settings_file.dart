import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:phonolite_app/data/files/atomic_file.dart';
import 'package:phonolite_app/data/storage/preferences/settings_files.dart';

/// The file and JSON mechanics shared by preference stores.
///
/// Stores own their schema, defaults, managed-path rules and error policy. This
/// component owns resolution, map encoding, atomic replacement when requested,
/// and serialized read-modify-write updates to one physical file.
class JsonSettingsFile {
  final String name;
  final SettingsFiles files;
  final bool atomicWrites;
  static final Map<String, Future<void>> _updates = {};

  const JsonSettingsFile({required this.name, this.files = const SettingsFiles(), this.atomicWrites = false});

  Future<Map<String, dynamic>?> read({File? source}) async {
    final file = source ?? await files.resolve(name);

    final List<int> bytes;
    try {
      bytes = await file.readAsBytes();
    } on PathNotFoundException {
      return null;
    }

    // Decode separately so malformed UTF-8 and malformed JSON both report corrupt content.
    final decoded = jsonDecode(utf8.decode(bytes));
    return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
  }

  /// Replace the whole file after any in-flight [write] or [update] to the same path.
  Future<void> write(Map<String, dynamic> value) async {
    final file = await files.resolve(name, createDirectory: true);

    await _serialized(file, () => _write(file, value));
  }

  /// Preserve unrelated keys and serialize updates across store instances.
  ///
  /// Only malformed content is replaced. I/O failures leave the previous file intact.
  Future<void> update(
    void Function(Map<String, dynamic> value) change, {
    void Function(Object error)? onReadError,
  }) async {
    final file = await files.resolve(name, createDirectory: true);

    await _serialized(file, () async {
      Map<String, dynamic>? value;

      try {
        value = await read(source: file);
      } on FormatException catch (error) {
        // The next explicit update repairs corrupt JSON.
        onReadError?.call(error);
      }

      final payload = value ?? <String, dynamic>{};

      change(payload);

      await _write(file, payload);
    });
  }

  /// Runs [action] after every queued operation on the same physical file.
  Future<void> _serialized(File file, Future<void> Function() action) async {
    final path = file.absolute.path;
    final key = Platform.isWindows ? path.toLowerCase() : path;
    final previous = _updates[key] ?? Future<void>.value();

    final next = previous.then((_) => action());

    // Store a successful tail so callers can handle their own errors without
    // preventing another queued operation from running.
    final tail = next.then<void>((_) {}, onError: (Object _, StackTrace __) {});

    _updates[key] = tail;

    try {
      await next;
    } finally {
      if (identical(_updates[key], tail)) {
        // The removed entry is [tail], which never completes with an error.
        unawaited(_updates.remove(key));
      }
    }
  }

  Future<void> _write(File file, Map<String, dynamic> value) async {
    final encoded = jsonEncode(value);

    if (!atomicWrites) {
      await file.writeAsString(encoded);

      return;
    }

    await replaceFileAtomically(file, (temporary) => temporary.writeAsString(encoded, flush: true));
  }
}
