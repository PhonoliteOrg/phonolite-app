import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:phonolite_app/application/downloads/offline_download_manager.dart';
import 'package:phonolite_app/data/models/downloads/offline_track_metadata.dart';
import 'package:phonolite_app/data/models/downloads/offline_vibe_vectors.dart';
import 'package:phonolite_app/data/models/server/server_capabilities.dart';
import 'package:phonolite_app/data/storage/offline/library/offline_library.dart';
import 'package:phonolite_app/infrastructure/server/server_connection.dart';
import 'package:sqlite3/sqlite3.dart';

import '../support/auth_test_helpers.dart';
import '../support/offline_library_test_helpers.dart';

const _server = 'https://server.test/api';

OfflineVibeVectors _vectors(int value, {String model = 'vibe-small-v1'}) =>
    OfflineVibeVectors.of(model, List.filled(OfflineVibeVectors.length, value))!;

OfflineTrackMetadata _metadata(String trackId, {OfflineVibeVectors? vibe}) {
  final metadata = offlineTestOfflineMetadata(
    trackId: trackId,
    schemaVersion: OfflineTrackMetadata.currentSchemaVersion,
  );

  return OfflineTrackMetadata(
    schemaVersion: metadata.schemaVersion,
    track: metadata.track,
    album: metadata.album,
    artist: metadata.artist,
    vibe: vibe,
  );
}

class _VibeServer extends ServerConnection {
  _VibeServer({required this.vibe, required this.indexed}) : super(baseUrl: _server) {
    setTrust(testServerTrust);
  }

  final bool vibe;

  /// Tracks the server has vectors for.
  final Set<String> indexed;
  final reads = <String>[];

  @override
  Future<ServerCapabilities> fetchCapabilities() async => ServerCapabilities(
    downloadJobsV2: false,
    eventReplayV2: false,
    metadataSnapshotsV2: false,
    trackFileContractV2: false,
    vibeShuffle: vibe,
  );

  @override
  Future<OfflineTrackMetadata> fetchOfflineMetadata(String trackId) async {
    reads.add(trackId);

    return _metadata(trackId, vibe: indexed.contains(trackId) ? _vectors(7) : null);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;
  late OfflineLibraryStorage storage;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('offline_vibe_vectors_');
    storage = OfflineLibraryStorage(baseDirectory: directory, keepDatabaseOpen: true);
  });

  tearDown(() async {
    await storage.close();
    await directory.delete(recursive: true);
  });

  /// Downloads `track-0` to `track-<count - 1>` from [_server] and returns their local track IDs.
  Future<List<String>> seed(int count) async {
    final prepared = await storage.prepareDownloads([
      for (var index = 0; index < count; index++)
        offlineTestDownload(
          serverBaseUrl: _server,
          track: offlineTestTrack(id: 'track-$index', title: 'Song $index'),
          filePath: (await offlineTestMediaFile(directory, '$index.mp3')).path,
        ),
    ]);
    await storage.upsertDownloads(prepared);

    return [for (final download in prepared) download.localTrackId!];
  }

  Future<void> withDatabase(void Function(Database database) change) async {
    final metadata = await storage.metadataRoot();
    await storage.close();
    final database = sqlite3.open('${metadata.path}${Platform.pathSeparator}phonolite_offline.sqlite');
    try {
      change(database);
    } finally {
      database.dispose();
    }
  }

  group('offline metadata schema 7', () {
    test('reads VIBE vectors as signed bytes and writes them back unchanged', () {
      final bytes = [for (var index = 0; index < OfflineVibeVectors.length; index++) index - 72];
      final json = _metadata('track-0').toJson()
        ..['vibe'] = {
          'model': 'vibe-small-v1',
          'vectors': base64Encode([for (final byte in bytes) byte & 0xff]),
        };

      final metadata = OfflineTrackMetadata.fromJson(json);

      expect(metadata.vibe?.model, 'vibe-small-v1');
      expect(metadata.vibe?.vectors, bytes);
      expect(OfflineTrackMetadata.fromJson(metadata.toJson()).vibe?.vectors, bytes);
    });

    test('metadata without usable vectors still reads, without them', () {
      for (final vibe in [
        null,
        {'model': 'vibe-small-v1', 'vectors': base64Encode(List.filled(OfflineVibeVectors.length - 1, 1))},
        {'model': '', 'vectors': base64Encode(List.filled(OfflineVibeVectors.length, 1))},
        {'model': 'vibe-small-v1', 'vectors': 'not base64!'},
        'vectors',
      ]) {
        final json = _metadata('track-0').toJson()..['vibe'] = vibe;
        final metadata = OfflineTrackMetadata.fromJson(json);

        expect(metadata.vibe, isNull, reason: '$vibe');
        expect(metadata.track.id, 'track-0');
      }
    });
  });

  group('stored vectors', () {
    test('are read per downloaded song, by local track ID', () async {
      final local = await seed(3);
      await storage.upsertOfflineMetadataFragments(_server, {
        'track-0': _metadata('track-0', vibe: _vectors(-3)),
        'track-1': _metadata('track-1'),
        'track-2': _metadata('track-2', vibe: _vectors(5, model: 'vibe-large-v2')),
      });

      final vectors = await storage.readVibeVectors();

      expect(vectors.keys, unorderedEquals([local[0], local[2]]));
      expect(vectors[local[0]]!.model, 'vibe-small-v1');
      expect(vectors[local[0]]!.vectors, everyElement(-3));
      expect(vectors[local[2]]!.model, 'vibe-large-v2');
    });

    test('stay when later metadata has none and change when it has others', () async {
      final local = (await seed(1)).single;
      await storage.upsertOfflineMetadataFragment(_server, 'track-0', _metadata('track-0', vibe: _vectors(1)));

      await storage.upsertOfflineMetadataFragment(_server, 'track-0', _metadata('track-0'));
      expect((await storage.readVibeVectors())[local]!.vectors, everyElement(1));

      await storage.upsertOfflineMetadataFragment(
        _server,
        'track-0',
        _metadata('track-0', vibe: _vectors(2, model: 'vibe-large-v2')),
      );
      final stored = (await storage.readVibeVectors())[local]!;
      expect(stored.model, 'vibe-large-v2');
      expect(stored.vectors, everyElement(2));
    });

    test('are not read for a song that is no longer downloaded', () async {
      await seed(1);
      await storage.upsertOfflineMetadataFragment(_server, 'track-0', _metadata('track-0', vibe: _vectors(1)));

      await storage.removeDownloads(await storage.readDownloads());

      expect(await storage.readVibeVectors(), isEmpty);
    });

    test('survive the upgrade from schema 13, which had no vector columns', () async {
      final local = (await seed(1)).single;
      await storage.upsertOfflineMetadataFragment(_server, 'track-0', _metadata('track-0'));
      await withDatabase((database) {
        database.execute('ALTER TABLE offline_metadata_fragments DROP COLUMN vibe_model');
        database.execute('ALTER TABLE offline_metadata_fragments DROP COLUMN vibe_vectors');
        database.execute("UPDATE metadata SET value = '13' WHERE key = 'schema_version'");
      });

      expect(await storage.readVibeVectors(), isEmpty);
      expect((await storage.readDownloads()).single.offlineMetadata?.track.id, 'track-0');
      await storage.upsertOfflineMetadataFragment(_server, 'track-0', _metadata('track-0', vibe: _vectors(4)));
      expect((await storage.readVibeVectors())[local]!.vectors, everyElement(4));
    });
  });

  group('metadata repair', () {
    Future<OfflineDownloadManager> repair(_VibeServer server) async {
      final manager = OfflineDownloadManager(connection: server, storage: storage);
      addTearDown(manager.dispose);
      await manager.load();
      server.setToken('session');
      await manager.repairOfflineMetadataFragments();

      return manager;
    }

    Future<void> storedDaysAgo(int days) => withDatabase((database) {
      final updatedAt = DateTime.now().subtract(Duration(days: days)).millisecondsSinceEpoch;
      database.execute('UPDATE offline_metadata_fragments SET updated_at = ?', [updatedAt]);
    });

    test('fetches songs stored without vectors a day ago again, from a server with VIBE', () async {
      final local = await seed(3);
      await storage.upsertOfflineMetadataFragments(_server, {
        'track-0': _metadata('track-0'),
        'track-1': _metadata('track-1', vibe: _vectors(1)),
        'track-2': _metadata('track-2'),
      });
      await storedDaysAgo(2);
      final server = _VibeServer(vibe: true, indexed: {'track-0'});

      await repair(server);

      expect(server.reads, unorderedEquals(['track-0', 'track-2']));
      expect((await storage.readVibeVectors()).keys, unorderedEquals([local[0], local[1]]));

      server.reads.clear();
      await repair(server);
      expect(server.reads, isEmpty, reason: 'track-2 waits another day');
    });

    test('leaves songs without vectors alone on a server without VIBE, or stored within the day', () async {
      await seed(2);
      await storage.upsertOfflineMetadataFragments(_server, {
        'track-0': _metadata('track-0'),
        'track-1': _metadata('track-1'),
      });
      final withVibe = _VibeServer(vibe: true, indexed: {'track-0'});
      await repair(withVibe);
      expect(withVibe.reads, isEmpty);

      await storedDaysAgo(2);
      final withoutVibe = _VibeServer(vibe: false, indexed: const {});
      await repair(withoutVibe);
      expect(withoutVibe.reads, isEmpty);
    });
  });
}
