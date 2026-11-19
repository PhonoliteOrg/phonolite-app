import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:phonolite_app/data/models/library/track.dart';
import 'package:phonolite_app/ui/features/playback/widgets/components/playback_track_details.dart';
import 'package:phonolite_app/ui/shared/music/artwork/album_art.dart';
import 'package:phonolite_app/ui/shared/music/artwork/artist_avatar.dart';

void main() {
  testWidgets('album, artist and playback artwork show the complete first grapheme', (tester) async {
    for (final entry in {'👩🏽‍🎤 Live': '👩🏽‍🎤', 'e\u0301tude': 'E\u0301', '': '?'}.entries) {
      final title = entry.key;
      await tester.pumpWidget(
        MaterialApp(
          home: Row(
            children: [
              AlbumArt(title: title, size: 48),
              ArtistAvatar(name: title, size: 48),
              PlaybackAlbumArtThumb(track: Track.fromJson({'id': 'track', 'title': title}), isLoading: false),
            ],
          ),
        ),
      );
      expect(find.text(entry.value), findsNWidgets(3));
    }
  });
}
