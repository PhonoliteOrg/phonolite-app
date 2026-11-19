import 'dart:io';

import 'package:flutter/foundation.dart';

import 'package:phonolite_app/data/models/preferences/offline_storage_settings.dart';
import 'package:phonolite_app/data/storage/logs/app_log.dart';
import 'package:phonolite_app/data/storage/preferences/json_settings_file.dart';
import 'package:phonolite_app/data/storage/preferences/settings_files.dart';

export 'package:phonolite_app/data/models/preferences/offline_storage_settings.dart';

class OfflineStorageSettingsStorage {
  static const String _fileName = 'offline_storage.json';

  final bool Function()? _usesManagedStoragePaths;
  final SettingsFiles _files;

  const OfflineStorageSettingsStorage({this._files = const SettingsFiles(), this._usesManagedStoragePaths});

  bool get usesManagedStoragePaths => _usesManagedStoragePaths?.call() ?? (!kIsWeb && Platform.isIOS);

  JsonSettingsFile get _file => JsonSettingsFile(name: _fileName, files: _files, atomicWrites: true);

  Future<OfflineStorageSettings> read() async {
    if (kIsWeb || usesManagedStoragePaths) return const OfflineStorageSettings();
    return readRaw();
  }

  Future<OfflineStorageSettings> readRaw() async {
    if (kIsWeb) return const OfflineStorageSettings();
    try {
      return await _readFromDisk();
    } on FormatException catch (error) {
      // Corrupt content has no recoverable paths. Transient I/O failures propagate.
      AppLogger.warning('Offline storage settings are corrupt: $error');
      return const OfflineStorageSettings();
    }
  }

  /// Only the migration that copied a source may retire its saved location.
  Future<void> finishMigration({String? metadataDirectory, String? downloadsDirectory}) => _file.update((value) {
    final saved = OfflineStorageSettings.fromJson(value);
    if (metadataDirectory != null && saved.metadataDirectory == metadataDirectory) {
      value.remove('metadata_directory');
    }
    if (downloadsDirectory != null && saved.downloadsDirectory == downloadsDirectory) {
      value.remove('downloads_directory');
    }
  });

  Future<void> write(OfflineStorageSettings settings) async {
    if (kIsWeb || usesManagedStoragePaths) {
      return;
    }

    try {
      await _file.write(settings.toJson());
    } catch (err) {
      AppLogger.warning('Failed to persist offline storage settings: $err');

      rethrow;
    }
  }

  Future<OfflineStorageSettings> _readFromDisk() async {
    final value = await _file.read();
    if (value == null) {
      return const OfflineStorageSettings();
    }

    return OfflineStorageSettings.fromJson(value);
  }
}
