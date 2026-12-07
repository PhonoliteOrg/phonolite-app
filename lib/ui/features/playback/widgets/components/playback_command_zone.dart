import 'package:flutter/material.dart';

import 'package:phonolite_app/application/app/app_controller.dart';
import 'package:phonolite_app/application/controllers/playback/playback_controls_controller.dart';
import 'package:phonolite_app/ui/features/playback/widgets/components/playback_play_button.dart';
import 'package:phonolite_app/ui/features/playback/widgets/components/playback_mode_button.dart';
import 'package:phonolite_app/ui/shared/design_system/controls/obsidian_hud_icon_button.dart';
import 'package:phonolite_app/ui/shared/design_system/icons/phonolite_icons.dart';
import 'package:phonolite_app/ui/shared/design_system/layout/obsidian_scale.dart';

class PlaybackCommandZone extends StatelessWidget {
  final PlaybackState state;
  final VoidCallback onPlayPause;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final VoidCallback onStop;
  final VoidCallback onShuffle;
  final VoidCallback onRepeat;

  const PlaybackCommandZone({
    super.key,
    required this.state,
    required this.onPlayPause,
    required this.onPrev,
    required this.onNext,
    required this.onStop,
    required this.onShuffle,
    required this.onRepeat,
  });

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final iconSize = s(24);

    final transportEnabled = PlaybackControlsController.transportControlsEnabled(state);
    final playEnabled = transportEnabled && !state.isLoading;

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            PlaybackModeButton.shuffle(mode: state.shuffleMode, onPressed: onShuffle, size: iconSize),
            SizedBox(width: s(6)),
            ObsidianHudIconButton(
              semanticLabel: 'Previous track',
              icon: PhonoliteIcons.skipBack,
              onPressed: transportEnabled ? onPrev : null,
              size: iconSize,
            ),
            SizedBox(width: s(8)),
            PlaybackHudPlayButton(
              icon: state.isPlaying ? Icons.pause : Icons.play_arrow,
              semanticLabel: state.isPlaying ? 'Pause' : 'Play',
              onPressed: playEnabled ? onPlayPause : null,
            ),
            SizedBox(width: s(8)),
            ObsidianHudIconButton(
              semanticLabel: 'Stop',
              icon: PhonoliteIcons.square,
              onPressed: transportEnabled ? onStop : null,
              size: iconSize,
            ),
            SizedBox(width: s(6)),
            ObsidianHudIconButton(
              semanticLabel: 'Next track',
              icon: PhonoliteIcons.skipForward,
              onPressed: transportEnabled ? onNext : null,
              size: iconSize,
            ),
            SizedBox(width: s(6)),
            PlaybackModeButton.repeat(mode: state.repeatMode, onPressed: onRepeat, size: iconSize),
          ],
        ),
      ],
    );
  }
}
