import 'dart:ffi' as ffi;
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:phonolite_vibe/phonolite_vibe.dart';

void main() {
  final linuxArchitecture = ffi.Abi.current() == ffi.Abi.linuxArm64 ? 'arm64' : 'x64';
  final candidates = [
    if (Platform.environment['PHONOLITE_VIBE_LIBRARY'] case final String library) library,
    if (Platform.isWindows) ...[
      'build/windows/x64/plugins/phonolite_vibe/phonolite_vibe.dll',
      'packages/phonolite_vibe/native/vibe_player/target/release/phonolite_vibe.dll',
    ],
    if (Platform.isLinux)
      for (final mode in ['debug', 'profile', 'release'])
        'build/linux/$linuxArchitecture/$mode/plugins/phonolite_vibe/libphonolite_vibe.so',
  ];
  final libraryPath = candidates.where((path) => File(path).existsSync()).firstOrNull;
  // Loading the built picker here lets each picker isolate find it by name. Nothing else native is opened.
  if (libraryPath != null) {
    ffi.DynamicLibrary.open(File(libraryPath).absolute.path);
  }
  final skip = libraryPath == null ? 'Requires a compiled picker; set PHONOLITE_VIBE_LIBRARY.' : false;

  /// Forty songs by eight artists; songs of the same artist sound alike.
  List<VibeSong> library() => [
    for (var index = 0; index < 40; index++)
      VibeSong(
        id: 'song-$index',
        vectors: Int8List.fromList([
          for (var dimension = 0; dimension < vibeVectorLength; dimension++) (index % 8) * 12 - 48 + dimension % 3,
        ]),
        length: const Duration(minutes: 3),
        artistIds: ['artist-${index % 8}'],
      ),
  ];

  test('chooses from the tapped song without repeating songs or artists back to back', () async {
    final songs = library();
    final picker = (await NativeVibePicker.start(songs, startId: 'song-0', seed: 7))!;
    addTearDown(picker.close);
    final played = ['song-0'];

    for (var index = 0; index < 12; index++) {
      final choice = picker.choice;
      played.add(songs[choice.current].id);
      final ending = index.isEven ? VibeEnding.finished : VibeEnding.skipped;
      final next = await picker.next(ending, heard: const Duration(seconds: 20), liked: index == 2);
      expect(next, isNotNull);
      if (ending == VibeEnding.finished) {
        expect(next!.current, choice.afterFinish, reason: 'a finished song is followed by the prepared one');
      }
    }

    expect(played.toSet(), hasLength(played.length));
    for (var index = 1; index < played.length; index++) {
      final artist = songs.firstWhere((song) => song.id == played[index]).artistIds;
      final before = songs.firstWhere((song) => song.id == played[index - 1]).artistIds;
      expect(artist, isNot(before), reason: '${played[index - 1]} then ${played[index]}');
    }
  }, skip: skip);

  test('a tapped song restarts the session, and a closed picker refuses calls', () async {
    final songs = library();
    final picker = (await NativeVibePicker.start(songs, seed: 3))!;

    final restarted = await picker.restart('song-21');
    expect(restarted, isNotNull);
    expect(songs[restarted!.current].id, isNot('song-21'));
    // A song without vectors, which the picker does not know, keeps the taste learned so far.
    expect(await picker.restart('not-a-song'), isNotNull);

    await picker.close();
    await expectLater(picker.next(VibeEnding.skipped, heard: Duration.zero, liked: false), throwsStateError);
  }, skip: skip);

  test('starts with nothing to choose only when no song is long enough to serve', () async {
    final short = [
      for (final song in library().take(3))
        VibeSong(id: song.id, vectors: song.vectors, length: const Duration(seconds: 30), artistIds: song.artistIds),
    ];

    expect(await NativeVibePicker.start(short, seed: 1), isNull);
    expect(() => NativeVibePicker.start([...short, short.first], seed: 1), throwsArgumentError);
  }, skip: skip);
}
