import 'package:phonolite_vibe/phonolite_vibe.dart';

import 'package:phonolite_app/data/models/downloads/offline_vibe_vectors.dart';
import 'package:phonolite_app/data/models/library/track.dart';

/// The downloaded songs a VIBE session on the device can choose from: those whose server sent VIBE vectors.
///
/// Vectors from different models are not comparable, so the catalogue holds one model's songs: the model most of the
/// downloaded songs have.
class VibeDeviceCatalogue {
  /// Songs of one to twelve minutes, or of unknown length, the device needs before it plays VIBE.
  static const minimumSongs = 30;

  static const _shortest = Duration(minutes: 1);
  static const _longest = Duration(minutes: 12);

  /// The songs in the order the picker knows them: [songs] and [tracks] share positions.
  final List<Track> tracks;
  final List<VibeSong> songs;

  /// Songs the picker may choose, by their length.
  final int servable;

  const VibeDeviceCatalogue._(this.tracks, this.songs, this.servable);

  /// The [downloaded] songs that have [vectors], which are keyed by local track ID.
  factory VibeDeviceCatalogue.of(Iterable<Track> downloaded, Map<String, OfflineVibeVectors> vectors) {
    final models = <String, int>{};
    for (final stored in vectors.values) {
      models[stored.model] = (models[stored.model] ?? 0) + 1;
    }

    final model = models.entries
        .fold<MapEntry<String, int>?>(null, (best, entry) => best == null || entry.value > best.value ? entry : best)
        ?.key;
    final tracks = <Track>[];
    final songs = <VibeSong>[];
    final ids = <String>{};
    var servable = 0;

    for (final track in downloaded) {
      final id = idOf(track);
      final stored = vectors[id];
      if (stored == null || stored.model != model || !ids.add(id)) {
        continue;
      }

      final length = track.durationMs > 0 ? Duration(milliseconds: track.durationMs) : null;
      if (length == null || (length >= _shortest && length <= _longest)) {
        servable++;
      }

      tracks.add(track);
      songs.add(VibeSong(id: id, vectors: stored.vectors, length: length, artistIds: _artistIds(track)));
    }

    return VibeDeviceCatalogue._(List.unmodifiable(tracks), List.unmodifiable(songs), servable);
  }

  /// Whether there are enough songs for VIBE.
  bool get playable => servable >= minimumSongs;

  /// The ID the catalogue and its picker know a downloaded [track] by.
  static String idOf(Track track) => track.localId ?? track.id;

  /// Credited artist IDs, or the artist's name for a song without any, so songs by one artist are spaced apart.
  static List<String> _artistIds(Track track) {
    final ids = {
      for (final id in track.artistIds)
        if (id.trim().isNotEmpty) id,
      if (track.artistId case final id? when id.trim().isNotEmpty) id,
    };
    if (ids.isNotEmpty) {
      return ids.toList(growable: false);
    }

    final name = track.artist.trim();

    return name.isEmpty ? const [] : ['name:$name'];
  }
}
