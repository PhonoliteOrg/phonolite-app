import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:phonolite_app/application/playback/vibe_device_catalogue.dart';
import 'package:phonolite_app/application/playback/vibe_shuffle_deck.dart';
import 'package:phonolite_app/data/models/app/action_scope.dart';
import 'package:phonolite_app/data/models/downloads/offline_vibe_vectors.dart';
import 'package:phonolite_app/data/models/library/track.dart';
import 'package:phonolite_app/data/models/playback/device_playback_snapshot.dart';
import 'package:phonolite_app/data/models/playback/shuffle_mode.dart';
import 'package:phonolite_app/data/models/playback/vibe_report.dart';
import 'package:phonolite_app/data/models/server/server_capabilities.dart';
import 'package:phonolite_app/data/models/server/vibe_picks.dart';
import 'package:phonolite_app/infrastructure/server/server_connection.dart';

import '../support/offline_library_test_helpers.dart';

void main() {
  group('VIBE deck', () {
    test('a session started from a playing song plays its pick next without a report', () {
      final deck = VibeShuffleDeck.following(_track('a'), _picks(1, 'b', 'c'));

      expect(deck.liveIsJudged, isFalse);
      expect(deck.successor?.track.id, 'b');
      expect(deck.successor?.move, VibeMove.upcoming);
      expect(deck.advance(VibeMove.upcoming), isNull);
      expect(_ids(deck), ['a', 'b']);
      expect(deck.liveIsJudged, isTrue);
      expect(deck.successor?.track.id, 'c');
      expect(deck.successor?.move, VibeMove.afterFinish);
    });

    test('playing the offered song through returns the finished song, and the answer confirms it', () {
      final deck = VibeShuffleDeck.starting(_picks(1, 'a', 'b'));

      final finished = deck.advance(VibeMove.afterFinish);

      expect(finished?.id, 'a');
      expect(deck.current.id, 'b');
      expect(deck.successor, isNull);
      expect(deck.confirmFinished(_picks(2, 'b', 'c')), isTrue);
      expect(deck.step, 2);
      expect(deck.successor?.track.id, 'c');
      expect(deck.confirmFinished(_picks(3, 'x', 'y')), isFalse);
      expect(deck.step, 3);
    });

    test('Previous and replays move through played songs and come back to the live song', () {
      final deck = VibeShuffleDeck.starting(_picks(1, 'a', 'b'))
        ..playNext(_picks(2, 'c', 'd'))
        ..playNext(_picks(3, 'e', 'f'));

      expect(deck.back(), isTrue);
      expect(deck.back(), isTrue);
      expect(deck.back(), isFalse);
      expect(deck.current.id, 'a');
      expect(deck.successor?.move, VibeMove.replay);
      deck.advance(VibeMove.replay);
      deck.advance(VibeMove.replay);
      expect(deck.atLive, isTrue);
      expect(deck.successor?.track.id, 'f');
    });

    test('a restart from a tapped song drops the songs ahead and waits with the new pick', () {
      final deck = VibeShuffleDeck.starting(_picks(1, 'a', 'b'))..playNext(_picks(2, 'c', 'd'));
      deck.back();

      deck.restartFrom(_track('t'), _picks(3, 'u', 'v'));

      expect(_ids(deck), ['a', 't']);
      expect(deck.current.id, 't');
      expect(deck.liveIsJudged, isFalse);
      expect(deck.successor?.track.id, 'u');
      expect(deck.successor?.move, VibeMove.upcoming);
    });

    test('a replacement session keeps the songs played for Previous', () {
      final deck = VibeShuffleDeck.starting(_picks(1, 'a', 'b'))..playNext(_picks(2, 'c', 'd'));

      final now = deck.continuedBy(_picks(1, 'e', 'f', session: 'next'));
      final after = deck.continuedAfterLive(_picks(1, 'g', 'h', session: 'next'));

      expect(now.sessionId, 'next');
      expect(_ids(now), ['a', 'c', 'e']);
      expect(now.current.id, 'e');
      expect(_ids(after), ['a', 'c']);
      expect(after.successor?.track.id, 'g');
      expect(after.successor?.move, VibeMove.upcoming);
    });

    test('a repeat is noted only for the live song and cleared by the next song', () {
      final deck = VibeShuffleDeck.starting(_picks(1, 'a', 'b'))..looped();

      expect(deck.liveLooped, isTrue);
      deck.playNext(_picks(2, 'c', 'd'));
      expect(deck.liveLooped, isFalse);
      deck
        ..back()
        ..looped();
      expect(deck.liveLooped, isFalse);
    });

    test('history keeps the most recent songs', () {
      final deck = VibeShuffleDeck.starting(_picks(1, 'song-0', null));
      for (var index = 1; index <= VibeShuffleDeck.historyLimit + 5; index++) {
        deck.playNext(_picks(index + 1, 'song-$index', null));
      }

      expect(deck.tracks, hasLength(VibeShuffleDeck.historyLimit));
      expect(deck.tracks.first.id, 'song-6');
      expect(deck.current.id, 'song-${VibeShuffleDeck.historyLimit + 5}');
    });

    test('answers for another session are refused', () {
      final deck = VibeShuffleDeck.starting(_picks(1, 'a', 'b'));

      expect(() => deck.playNext(_picks(2, 'c', 'd', session: 'other')), throwsStateError);
    });
  });

  test('VIBE requests carry the client, step and report the server expects', () async {
    final requests = <http.Request>[];
    final connection = ServerConnection(
      baseUrl: 'https://music.test/api',
      client: MockClient((request) async {
        requests.add(request);
        if (request.method == 'DELETE') return http.Response('', 204);
        return http.Response(
          jsonEncode({
            'session_id': 'session /id',
            'step': requests.length,
            'pick': offlineTestTrack(id: 'pick').toJson(),
            'after_finish': requests.length == 1 ? offlineTestTrack(id: 'after').toJson() : null,
          }),
          200,
        );
      }),
    );
    connection.setToken('account-token');

    final created = await connection.createVibeSession(clientId: 'device', startTrackId: 'start');
    final skipped = await connection.reportVibeSong(
      created.sessionId,
      clientId: 'device',
      step: created.step,
      report: const VibeReport(
        trackId: 'pick',
        outcome: VibeOutcome.skipped,
        heard: Duration(milliseconds: 4200),
        liked: true,
      ),
    );
    await connection.reportVibeSong(
      created.sessionId,
      clientId: 'device',
      step: skipped.step,
      report: const VibeReport(trackId: 'pick', outcome: VibeOutcome.finished, heard: Duration.zero, liked: false),
    );
    await connection.restartVibeSession(created.sessionId, clientId: 'device', step: 3, trackId: 'tapped');
    await connection.endVibeSession(created.sessionId, clientId: 'device');

    expect(created.pick.id, 'pick');
    expect(created.afterFinish?.id, 'after');
    expect(skipped.afterFinish, isNull);
    expect(requests.map((request) => '${request.method} ${request.url.path}'), [
      'POST /api/library/vibe/sessions',
      'POST /api/library/vibe/sessions/session%20%2Fid/next',
      'POST /api/library/vibe/sessions/session%20%2Fid/next',
      'POST /api/library/vibe/sessions/session%20%2Fid/restart',
      'DELETE /api/library/vibe/sessions/session%20%2Fid',
    ]);
    final bodies = requests.take(4).map((request) => jsonDecode(request.body)).toList();
    expect(bodies[0], {'client_id': 'device', 'start_track_id': 'start'});
    expect(bodies[1], {
      'client_id': 'device',
      'step': 1,
      'track_id': 'pick',
      'outcome': 'skipped',
      'heard_ms': 4200,
      'liked': true,
    });
    expect(bodies[2], {'client_id': 'device', 'step': 2, 'track_id': 'pick', 'outcome': 'finished', 'liked': false});
    expect(bodies[3], {'client_id': 'device', 'step': 3, 'track_id': 'tapped'});
    expect(requests.last.url.queryParameters, {'client_id': 'device'});
    expect(requests.every((request) => request.headers['Authorization'] == 'Bearer account-token'), isTrue);
  });

  testWidgets('starting a VIBE session waits for a server still reading its indexed tracks', (tester) async {
    final connection = ServerConnection(
      baseUrl: 'https://music.test/api',
      client: MockClient((request) async {
        await Future<void>.delayed(const Duration(seconds: 12));
        return http.Response(
          jsonEncode({'session_id': 'session', 'step': 1, 'pick': offlineTestTrack(id: 'pick').toJson()}),
          200,
        );
      }),
    );
    connection.setToken('account-token');

    final created = connection.createVibeSession(clientId: 'device');
    await tester.pump(const Duration(seconds: 13));

    expect((await created).pick.id, 'pick');
  });

  test('servers report VIBE shuffle only while it is on', () {
    final base = {'download_jobs_v2': '1'};

    expect(ServerCapabilities.fromJson({...base, 'vibe_shuffle': '1'}).vibeShuffle, isTrue);
    expect(ServerCapabilities.fromJson({...base, 'vibe_shuffle': '0'}).vibeShuffle, isFalse);
    expect(ServerCapabilities.fromJson(base).vibeShuffle, isFalse);
  });

  test('the device remembers VIBE as the server shuffle mode', () {
    final snapshot = DevicePlaybackSnapshot(serverShuffleMode: ShuffleMode.vibe, shuffleScope: ActionScope.server);

    final restored = DevicePlaybackSnapshot.fromJson(jsonDecode(jsonEncode(snapshot.toJson())) as Map<String, dynamic>);

    expect(restored.serverShuffleMode, ShuffleMode.vibe);
  });

  group('VIBE on the device', () {
    OfflineVibeVectors vectors(String model) => OfflineVibeVectors.of(model, List.filled(OfflineVibeVectors.length, 1))!;

    test('uses the songs of the model most downloaded songs have, once each', () {
      final songs = [for (var index = 0; index < 5; index++) _track('$index')];
      final catalogue = VibeDeviceCatalogue.of([...songs, songs[0]], {
        '0': vectors('vibe-small-v1'),
        '1': vectors('vibe-large-v2'),
        '2': vectors('vibe-small-v1'),
        '4': vectors('vibe-small-v1'),
      });

      expect(catalogue.songs.map((song) => song.id), ['0', '2', '4']);
      expect(catalogue.tracks, [songs[0], songs[2], songs[4]]);
      expect(catalogue.songs.first.length, const Duration(minutes: 3));
      expect(catalogue.songs.first.artistIds, ['artist-1']);
    });

    test('plays once enough songs of one to twelve minutes, or of unknown length, have vectors', () {
      Map<String, OfflineVibeVectors> all(List<Track> tracks) => {
        for (final track in tracks) track.id: vectors('vibe-small-v1'),
      };
      final enough = [
        for (var index = 0; index < VibeDeviceCatalogue.minimumSongs; index++)
          offlineTestTrack(id: '$index', durationMs: index.isEven ? 0 : 60000),
      ];
      final short = [...enough.skip(1), offlineTestTrack(id: 'short', durationMs: 59000)];
      final long = [...enough.skip(1), offlineTestTrack(id: 'long', durationMs: 721000)];

      expect(VibeDeviceCatalogue.of(enough, all(enough)).playable, isTrue);
      expect(VibeDeviceCatalogue.of(enough.skip(1), all(enough)).playable, isFalse);
      for (final tracks in [short, long]) {
        final catalogue = VibeDeviceCatalogue.of(tracks, all(tracks));
        expect(catalogue.songs, hasLength(VibeDeviceCatalogue.minimumSongs), reason: 'the picker still knows it');
        expect(catalogue.playable, isFalse);
      }
      expect(VibeDeviceCatalogue.of(enough, const {}).playable, isFalse);
    });
  });
}

Track _track(String id) => offlineTestTrack(id: id);

VibePicks _picks(int step, String pick, String? afterFinish, {String session = 'session'}) => VibePicks(
  sessionId: session,
  step: step,
  pick: _track(pick),
  afterFinish: afterFinish == null ? null : _track(afterFinish),
);

List<String> _ids(VibeShuffleDeck deck) => deck.tracks.map((track) => track.id).toList();
