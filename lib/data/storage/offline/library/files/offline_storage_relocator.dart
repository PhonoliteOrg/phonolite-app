part of '../offline_library.dart';

class _OfflineStorageRelocator {
  final OfflineLibraryStorage _host;

  _OfflineStorageRelocator(this._host);

  bool get _usesManagedStoragePaths => _host.baseDirectory == null && _host.preferences.usesManagedOfflineDirectories;

  Future<OfflineStorageLocations> resolveStorageLocations() async {
    if (_usesManagedStoragePaths) {
      final defaultRoot = await _defaultOfflineRoot();

      return OfflineStorageLocations(
        metadataDirectory: defaultRoot.path,
        downloadsDirectory: defaultRoot.path,
        metadataDirectoryIsDefault: true,
        downloadsDirectoryIsDefault: true,
      );
    }

    final settings = _host.baseDirectory == null && _host.metadataDirectory == null && _host.downloadsDirectory == null
        ? await _host.preferences.loadOfflineDirectories()
        : const OfflineStorageSettings();
    final configuredMetadata = _host.metadataDirectory?.absolute.path ?? settings.metadataDirectory;
    final configuredDownloads = _host.downloadsDirectory?.absolute.path ?? settings.downloadsDirectory;
    final defaultRoot = configuredMetadata == null || configuredDownloads == null ? await _defaultOfflineRoot() : null;
    final metadataPath = configuredMetadata ?? defaultRoot!.path;
    final downloadsPath = configuredDownloads ?? defaultRoot!.path;

    return OfflineStorageLocations(
      metadataDirectory: metadataPath,
      downloadsDirectory: downloadsPath,
      metadataDirectoryIsDefault: configuredMetadata == null,
      downloadsDirectoryIsDefault: configuredDownloads == null,
    );
  }

  Future<void> updateStorageLocations({
    Object? metadataDirectory = OfflineLibraryStorage._storageUnset,
    Object? downloadsDirectory = OfflineLibraryStorage._storageUnset,
  }) async {
    if (kIsWeb || _usesManagedStoragePaths) {
      return;
    }

    final current = await _host.preferences.loadOfflineDirectories();

    await _host.close();

    final currentLocations = await _host.resolveStorageLocations();
    var next = current;

    if (metadataDirectory != OfflineLibraryStorage._storageUnset) {
      next = next.copyWith(metadataDirectory: _normalizeConfiguredDirectory(metadataDirectory as String?));
    }

    if (downloadsDirectory != OfflineLibraryStorage._storageUnset) {
      next = next.copyWith(downloadsDirectory: _normalizeConfiguredDirectory(downloadsDirectory as String?));
    }

    final defaultRoot = await _defaultOfflineRoot();
    final nextMetadataPath = next.metadataDirectory ?? defaultRoot.path;

    if (currentLocations.metadataDirectory != nextMetadataPath) {
      // The live library always wins: a database already in the target folder
      // (for example from an earlier move away from it) is stale and is moved
      // aside instead of being adopted.
      await _copyMetadataFilesIfNeeded(
        fromDirectory: Directory(currentLocations.metadataDirectory),
        toDirectory: Directory(nextMetadataPath),
        replaceExistingDatabase: true,
      );
    }

    if (next.downloadsDirectory != null) {
      await Directory(next.downloadsDirectory!).create(recursive: true);
    }

    await _host.preferences.saveOfflineDirectories(next);
  }

  Future<void> migrateManagedStoragePathsIfNeeded() async {
    if (kIsWeb || !_usesManagedStoragePaths) {
      return;
    }

    final legacy = await _host.preferences.loadLegacyOfflineDirectories();
    final legacyMetadataPath = legacy.metadataDirectory;
    final legacyDownloadsPath = legacy.downloadsDirectory;

    if (legacyMetadataPath == null && legacyDownloadsPath == null) {
      return;
    }

    final defaultRoot = await _defaultOfflineRoot();

    // Propagate copy failures so startup cannot reconcile downloads against an incomplete library.
    if (legacyMetadataPath != null) {
      final source = Directory(legacyMetadataPath);
      if (!await source.exists()) throw FileSystemException('Legacy metadata directory unavailable', source.path);
      await _copyMetadataFilesIfNeeded(fromDirectory: source, toDirectory: defaultRoot);
      await _host.preferences.finishOfflineMigration(metadataDirectory: legacyMetadataPath);
    }

    if (legacyDownloadsPath != null) {
      await _copyServerDownloadDirectoriesIfNeeded(
        fromDirectory: Directory(legacyDownloadsPath),
        toDirectory: defaultRoot,
      );
      await _host.preferences.finishOfflineMigration(downloadsDirectory: legacyDownloadsPath);
    }
  }

  Future<Directory> _defaultOfflineRoot() async {
    final base = await _resolveBaseDirectory();

    return Directory(_host._join(base.path, OfflineLibraryStorage._rootDirName));
  }

  Future<Directory> _resolveBaseDirectory() async {
    final override = _host.baseDirectory;
    if (override != null) {
      return override;
    }

    final provider = _host.defaultDirectoryProvider;
    if (provider != null) {
      return provider();
    }

    if (Platform.isWindows) {
      return WindowsAppStorage.directory() ?? await getApplicationSupportDirectory();
    }

    final supportDir = await getApplicationSupportDirectory();

    return Directory(_host._join(supportDir.path, 'Phonolite'));
  }

  Future<void> _copyMetadataFilesIfNeeded({
    required Directory fromDirectory,
    required Directory toDirectory,
    bool replaceExistingDatabase = false,
  }) async {
    if (fromDirectory.absolute.path == toDirectory.absolute.path) {
      return;
    }

    await toDirectory.create(recursive: true);

    await _snapshotDatabase(
      source: File(_host._join(fromDirectory.path, OfflineLibraryStorage._databaseFileName)),
      target: File(_host._join(toDirectory.path, OfflineLibraryStorage._databaseFileName)),
      replaceExisting: replaceExistingDatabase,
    );

    final indexSource = File(_host._join(fromDirectory.path, OfflineLibraryStorage._indexFileName));
    final indexTarget = File(_host._join(toDirectory.path, OfflineLibraryStorage._indexFileName));

    if (await indexSource.exists() && !await indexTarget.exists()) {
      await replaceFileAtomically(indexTarget, (temporary) => indexSource.copy(temporary.path));
    }

    final artwork = Directory(_host._join(fromDirectory.path, OfflineLibraryStorage._artDirName));
    if (await artwork.exists()) {
      await _copyDirectoryIfNeeded(
        fromDirectory: artwork,
        toDirectory: Directory(_host._join(toDirectory.path, OfflineLibraryStorage._artDirName)),
      );
    }
  }

  /// Copies [source] to [target] as one consistent SQLite snapshot.
  ///
  /// `VACUUM INTO` reads inside a single read transaction, so writers on other
  /// connections (the download actor) cannot tear the copy. The snapshot is
  /// written to a temporary file beside [target] and renamed into place only
  /// once complete, so an interrupted copy is never opened as the library. An
  /// existing [target] is kept unless [replaceExisting]; when replaced, it and
  /// its journal files are moved aside with a timestamp rather than deleted.
  Future<void> _snapshotDatabase({required File source, required File target, required bool replaceExisting}) async {
    if (!await source.exists()) {
      if (await target.exists()) {
        AppLogger.warning('No offline library at ${source.path}; keeping the existing library at ${target.path}');
      }

      return;
    }

    if (!replaceExisting && await target.exists()) {
      return;
    }

    final stamp = DateTime.now().millisecondsSinceEpoch;
    final temp = File('${target.path}.relocating-$stamp');

    try {
      final db = sqlite3.open(source.path);

      try {
        db.execute('PRAGMA busy_timeout = 5000');
        db.execute('VACUUM INTO ?', [temp.path]);
      } finally {
        db.dispose();
      }

      for (final suffix in const ['', '-wal', '-shm', '-journal']) {
        final existing = File('${target.path}$suffix');

        if (await existing.exists()) {
          await existing.rename('${target.path}$suffix.replaced-$stamp');
        }
      }

      await temp.rename(target.path);
    } finally {
      if (await temp.exists()) {
        await temp.delete();
      }
    }
  }

  Future<void> _copyServerDownloadDirectoriesIfNeeded({
    required Directory fromDirectory,
    required Directory toDirectory,
  }) async {
    if (fromDirectory.absolute.path == toDirectory.absolute.path) {
      return;
    }

    await toDirectory.create(recursive: true);

    await for (final entity in fromDirectory.list(recursive: false)) {
      if (entity is! Directory) {
        continue;
      }

      final name = entity.path.split(Platform.pathSeparator).last;

      if (!name.startsWith('server_')) {
        continue;
      }

      await _copyDirectoryIfNeeded(fromDirectory: entity, toDirectory: Directory(_host._join(toDirectory.path, name)));
    }
  }

  Future<void> _copyDirectoryIfNeeded({required Directory fromDirectory, required Directory toDirectory}) async {
    await toDirectory.create(recursive: true);

    await for (final entity in fromDirectory.list(recursive: false)) {
      final name = entity.path.split(Platform.pathSeparator).last;

      if (name.isEmpty) {
        continue;
      }

      final targetPath = _host._join(toDirectory.path, name);

      if (entity is Directory) {
        await _copyDirectoryIfNeeded(fromDirectory: entity, toDirectory: Directory(targetPath));
      } else if (entity is File) {
        final target = File(targetPath);

        if (!await target.exists()) {
          await replaceFileAtomically(target, (temporary) => entity.copy(temporary.path));
        }
      }
    }
  }

  String? _normalizeConfiguredDirectory(String? value) {
    final trimmed = value?.trim();

    if (trimmed == null || trimmed.isEmpty) {
      return null;
    }

    return Directory(trimmed).absolute.path;
  }
}

// Forwarding preserves the existing library entry point and virtual dispatch.
mixin _OfflineStorageRelocatorFacade {
  _OfflineStorageRelocator get _ownerLocations;

  Future<OfflineStorageLocations> resolveStorageLocations() => _ownerLocations.resolveStorageLocations();

  Future<void> updateStorageLocations({
    Object? metadataDirectory = OfflineLibraryStorage._storageUnset,
    Object? downloadsDirectory = OfflineLibraryStorage._storageUnset,
  }) => _ownerLocations.updateStorageLocations(
    metadataDirectory: metadataDirectory,
    downloadsDirectory: downloadsDirectory,
  );

  Future<void> migrateManagedStoragePathsIfNeeded() => _ownerLocations.migrateManagedStoragePathsIfNeeded();
}
