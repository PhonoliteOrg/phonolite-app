import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

Future<T> interruptWritesIn<T>(Directory directory, Future<T> Function() operation) {
  final parent = Zone.current;
  return IOOverrides.runZoned(
    operation,
    createFile: (path) {
      final file = parent.run(() => File(path));
      return file.parent.absolute.path == directory.absolute.path ? _InterruptedWrite(file) : file;
    },
  );
}

/// Fault after the first byte, at the same point for a direct or staged write.
class _InterruptedWrite extends Fake implements File {
  final File file;
  _InterruptedWrite(this.file);
  @override
  String get path => file.path;
  @override
  File get absolute => file.absolute;
  @override
  Future<Uint8List> readAsBytes() => file.readAsBytes();
  @override
  Future<File> writeAsString(
    String contents, {
    FileMode mode = FileMode.write,
    Encoding encoding = utf8,
    bool flush = false,
  }) => writeAsBytes(encoding.encode(contents), mode: mode, flush: flush);
  @override
  Future<File> create({bool recursive = false, bool exclusive = false}) =>
      file.create(recursive: recursive, exclusive: exclusive);
  @override
  Future<bool> exists() => file.exists();
  @override
  Future<FileSystemEntity> delete({bool recursive = false}) => file.delete(recursive: recursive);
  @override
  Future<File> writeAsBytes(List<int> bytes, {FileMode mode = FileMode.write, bool flush = false}) async {
    await file.writeAsBytes(bytes.take(1).toList(), mode: mode, flush: true);
    throw FileSystemException('Interrupted file write', path);
  }
}
