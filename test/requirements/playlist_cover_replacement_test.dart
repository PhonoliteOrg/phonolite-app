import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:phonolite_app/data/models/collections/playlist_image_edit.dart';
import 'package:phonolite_app/data/storage/offline/library/offline_library.dart';

import '../support/interrupted_file_write.dart';

void main() {
  test('an interrupted same-format cover replacement keeps the published image intact', () async {
    final root = await Directory.systemTemp.createTemp('playlist_cover_');
    addTearDown(() => root.delete(recursive: true));
    final storage = OfflineLibraryStorage(baseDirectory: root);
    addTearDown(storage.close);
    final playlist = await storage.createLocalPlaylist('Cover');
    PlaylistImageEdit cover(List<int> bytes) =>
        PlaylistImageEdit.replace(bytes: Uint8List.fromList(bytes), contentType: 'image/png');
    final saved = await storage.updateLocalPlaylistImage(playlist.id, cover([1, 2, 3]));
    final original = File(saved!.imagePath!);
    await expectLater(
      interruptWritesIn(original.parent, () => storage.updateLocalPlaylistImage(playlist.id, cover([4, 5, 6]))),
      throwsA(isA<FileSystemException>()),
    );
    expect(await original.readAsBytes(), [1, 2, 3]);
    expect((await storage.readLocalPlaylists()).single.imagePath, original.path);
    expect(await original.parent.list().map((entry) => entry.path).toList(), [original.path]);
  });
}
