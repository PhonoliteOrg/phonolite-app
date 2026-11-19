import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:phonolite_app/data/models/auth/auth_credentials.dart';
import 'package:phonolite_app/data/storage/auth/auth_storage.dart';
import 'package:phonolite_app/data/models/playback/custom_shuffle_settings.dart';
import 'package:phonolite_app/data/storage/preferences/custom_shuffle_settings_storage.dart';
import 'package:phonolite_app/data/storage/preferences/log_storage_settings_storage.dart';
import 'package:phonolite_app/data/storage/preferences/json_settings_file.dart';
import 'package:phonolite_app/data/storage/preferences/offline_storage_settings_storage.dart';
import 'package:phonolite_app/data/storage/preferences/playback_preferences.dart';
import 'package:phonolite_app/data/storage/preferences/settings_files.dart';
import '../support/auth_test_helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const vault = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
  final secrets = <String, String>{};
  late Directory temp;
  late SettingsFiles files;
  setUp(() async {
    secrets.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(vault, (call) async {
          final args = Map<String, dynamic>.from(call.arguments as Map);
          final key = args['key'] as String;
          if (call.method == 'read') return secrets[key];
          if (call.method == 'write') secrets[key] = args['value'] as String;
          if (call.method == 'delete') secrets.remove(key);
          return null;
        });
    temp = await Directory.systemTemp.createTemp('phonolite_settings_test_');
    files = SettingsFiles(
      directoryProvider: () async => Directory('${temp.path}/settings'),
    );
  });
  tearDown(() => temp.delete(recursive: true));

  test('a transient read error preserves every existing preference key', () async {
    final settings = _UnreadableSettings(files);
    await settings.write({'repeat_mode': 'one', 'volume': 1});
    final disk = await files.resolve(settings.name);
    final original = await disk.readAsBytes();
    await expectLater(settings.update((map) => map['volume'] = 0.5), throwsA(isA<FileSystemException>()));
    expect(await disk.readAsBytes(), original);
  });

  test('a failed shared file update does not poison queued updates', () async {
    final first = JsonSettingsFile(name: 'shared.json', files: files);
    final second = JsonSettingsFile(name: 'shared.json', files: files);
    await first.write({'kept': 'value'});
    final failed = first.update((value) => throw StateError('invalid update'));
    final failure = expectLater(failed, throwsStateError);
    final saved = second.update((value) => value['saved'] = true);
    await Future.wait([failure, saved]);
    expect(await first.read(), {'kept': 'value', 'saved': true});
  });

  test(
    'concurrent saves across instances preserve both preference keys',
    () async {
      final first = PlaybackPreferencesStorage(files: files);
      final second = PlaybackPreferencesStorage(files: files);
      final file = await files.resolve(
        'playback_prefs.json',
        createDirectory: true,
      );
      await file.writeAsString(jsonEncode({'future_key': 'kept'}));
      await Future.wait([
        for (var i = 0; i < 20; i++) ...[
          first.writeVolume(0.65),
          second.writeCollectionListMode(true),
        ],
      ]);
      expect(await first.readVolume(), 0.65);
      expect(await second.readCollectionListMode(), isTrue);
      expect(jsonDecode(await file.readAsString())['future_key'], 'kept');
    },
  );

  test('a failed preference write does not block a later save', () async {
    final prefs = PlaybackPreferencesStorage(files: files);
    final file = await files.resolve(
      'playback_prefs.json',
      createDirectory: true,
    );
    final blocker = Directory(file.path);
    await blocker.create();
    await prefs.writeVolume(0.5);
    await blocker.delete();
    await prefs.writeCollectionListMode(true);
    expect(await prefs.readCollectionListMode(), isTrue);
  });

  test(
    'reads do not create directories and stores preserve filenames',
    () async {
      const auth = AuthStorage();
      expect(await auth.read(), isNull);
      expect(await Directory('${temp.path}/settings').exists(), isFalse);
      const credentials = AuthCredentials(
        baseUrl: 'https://server.test',
        token: 'secret',
        username: 'listener',
        trust: testServerTrust,
      );
      await auth.write(credentials);
      expect((await auth.read())!.toJson(), credentials.toJson());
      expect(await (await files.resolve('auth.json')).exists(), isFalse);
      await auth.clear();
      expect(await auth.read(), isNull);
      await auth.clear();
    },
  );

  test('preference updates preserve unrelated keys and clamp volume', () async {
    final preferences = PlaybackPreferencesStorage(files: files);
    final file = await files.resolve(
      'playback_prefs.json',
      createDirectory: true,
    );
    await file.writeAsString(jsonEncode({'future_key': 'kept'}));
    await preferences.writeVolume(3);
    await preferences.writeCollectionListMode(true);
    expect(await preferences.readVolume(), 1);
    expect(await preferences.readCollectionListMode(), isTrue);
    expect(jsonDecode(await file.readAsString())['future_key'], 'kept');
    await file.writeAsString('{invalid');
    expect(await preferences.readVolume(), isNull);
    await preferences.writeVolume(-1);
    expect(await preferences.readVolume(), 0);
  });

  test(
    'shuffle normalization and malformed input defaults survive storage',
    () async {
      final shuffle = CustomShuffleSettingsStorage(files: files);
      await shuffle.write(
        const CustomShuffleSettings(
          artistIds: [' artist ', 'artist'],
          genres: [' ROCK ', 'rock'],
          localArtistIds: ['local'],
          localGenres: [' Jazz '],
        ),
      );
      final read = await shuffle.read();
      expect(read.artistIds, ['artist']);
      expect(read.genres, ['rock']);
      expect(read.localGenres, ['jazz']);
      final file = await files.resolve('shuffle_settings.json');
      await file.writeAsString('[]');
      expect((await shuffle.read()).artistIds, isEmpty);
      await file.writeAsString('{invalid');
      expect((await shuffle.read()).localArtistIds, isEmpty);
    },
  );

  test(
    'managed storage clears saved overrides in the injected location',
    () async {
      final unmanaged = OfflineStorageSettingsStorage(
        files: files,
        usesManagedStoragePaths: () => false,
      );
      await unmanaged.write(
        OfflineStorageSettings(
          metadataDirectory: temp.path,
          downloadsDirectory: temp.path,
        ),
      );
      final managed = OfflineStorageSettingsStorage(
        files: files,
        usesManagedStoragePaths: () => true,
      );
      expect((await managed.readRaw()).metadataDirectory, isNotNull);
      expect((await managed.read()).metadataDirectory, isNull);
      expect((await unmanaged.read()).downloadsDirectory, isNull);
      expect(
        await (await files.resolve('offline_storage.json')).exists(),
        isTrue,
      );
    },
  );

  test(
    'log paths persist separately and managed devices ignore custom folders',
    () async {
      final storage = LogStorageSettingsStorage(
        files: files,
        usesManagedStoragePaths: () => false,
      );
      final directory = Directory('${temp.path}/logs').absolute.path;
      await storage.write(directory);
      expect(await storage.read(), directory);
      final managed = LogStorageSettingsStorage(
        files: files,
        usesManagedStoragePaths: () => true,
      );
      expect(await managed.read(), isNull);
      await managed.write(directory);
      expect(await storage.read(), isNull);
      final file = await files.resolve('log_storage.json');
      await file.writeAsString('{invalid');
      expect(await storage.read(), isNull);
    },
  );

  test(
    'offline writes still propagate failures while auth writes tolerate them',
    () async {
      final blocker = File('${temp.path}/file');
      await blocker.writeAsString('not a directory');
      final blocked = SettingsFiles(
        directoryProvider: () async => Directory(blocker.path),
      );
      await expectLater(
        OfflineStorageSettingsStorage(
          files: blocked,
          usesManagedStoragePaths: () => false,
        ).write(const OfflineStorageSettings()),
        throwsA(isA<FileSystemException>()),
      );
      await const AuthStorage().write(
        const AuthCredentials(
          baseUrl: 'https://server.test',
          token: 'secret',
          username: 'listener',
          trust: testServerTrust,
        ),
      );
      expect(await blocker.readAsString(), 'not a directory');
    },
  );

  group('default settings directory', () {
    final support = Directory('support');
    final cache = Directory('cache');
    Future<Directory> supportDirectory() async => support;
    Future<Directory> cacheDirectory() async => cache;
    Future<Directory> unavailableCache() async => throw const FileSystemException('no cache');
    String phonolite(Directory parent) => '${parent.path}${Platform.pathSeparator}Phonolite';

    test('Windows uses Roaming AppData and falls back to the support directory', () async {
      final roaming = await SettingsFiles.defaultDirectory(
        operatingSystem: 'windows',
        environment: const {'APPDATA': 'roaming'},
        supportDirectoryProvider: supportDirectory,
      );
      final fallback = await SettingsFiles.defaultDirectory(
        cacheFirst: true,
        operatingSystem: 'windows',
        environment: const {},
        cacheDirectoryProvider: cacheDirectory,
        supportDirectoryProvider: supportDirectory,
      );

      expect(roaming.path, phonolite(Directory('roaming')));
      expect(fallback.path, support.path);
    });

    test('other platforms use the support directory unless the cache comes first', () async {
      for (final operatingSystem in const ['android', 'ios', 'linux', 'macos']) {
        Future<Directory> resolve({required bool cacheFirst, Future<Directory> Function()? cacheProvider}) =>
            SettingsFiles.defaultDirectory(
              cacheFirst: cacheFirst,
              operatingSystem: operatingSystem,
              environment: const {'APPDATA': 'roaming'},
              cacheDirectoryProvider: cacheProvider ?? cacheDirectory,
              supportDirectoryProvider: supportDirectory,
            );

        expect((await resolve(cacheFirst: false)).path, phonolite(support), reason: operatingSystem);
        expect((await resolve(cacheFirst: true)).path, phonolite(cache), reason: operatingSystem);
        expect(
          (await resolve(cacheFirst: true, cacheProvider: unavailableCache)).path,
          phonolite(support),
          reason: operatingSystem,
        );
      }
    });
  });
}

class _UnreadableSettings extends JsonSettingsFile {
  _UnreadableSettings(SettingsFiles files) : super(name: 'playback_prefs.json', files: files, atomicWrites: true);

  @override
  Future<Map<String, dynamic>?> read({File? source}) async => throw const FileSystemException('Read interrupted');
}
