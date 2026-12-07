import 'package:flutter/material.dart';

import 'package:phonolite_app/data/models/playback/playback_repeat_mode.dart';
import 'package:phonolite_app/data/models/playback/shuffle_mode.dart';
import 'package:phonolite_app/ui/features/playback/widgets/components/playback_repeat_label.dart';
import 'package:phonolite_app/ui/features/playback/widgets/components/playback_shuffle_labels.dart';
import 'package:phonolite_app/ui/shared/design_system/controls/obsidian_hud_icon_button.dart';
import 'package:phonolite_app/ui/shared/design_system/icons/phonolite_icons.dart';
import 'package:phonolite_app/ui/shared/design_system/icons/svg_asset_icon.dart';

/// Applies the same visible and accessible toggle state in every player layout.
class PlaybackModeButton extends StatelessWidget {
  final IconData _glyph;
  final String? _activeAsset;
  final String _label;
  final bool _active;
  final double size;
  final VoidCallback? onPressed;

  PlaybackModeButton.shuffle({super.key, required ShuffleMode mode, required this.size, this.onPressed})
    : _glyph = PhonoliteIcons.shuffle,
      _activeAsset = null,
      _label = playbackShuffleButtonLabel(mode),
      _active = mode != ShuffleMode.off;

  PlaybackModeButton.repeat({super.key, required PlaybackRepeatMode mode, required this.size, this.onPressed})
    : _glyph = PhonoliteIcons.repeat,
      _activeAsset = 'assets/icons/phonolite/repeat-one.svg',
      _label = playbackRepeatButtonLabel(mode),
      _active = mode == PlaybackRepeatMode.one;

  @override
  Widget build(BuildContext context) {
    final alternateArtwork = _active ? _activeAsset : null;
    return ObsidianHudIconButton(
      semanticLabel: _label,
      toggled: _active,
      isActive: _active,
      icon: alternateArtwork == null ? _glyph : null,
      iconWidget: alternateArtwork == null ? null : SvgAssetIcon(assetName: alternateArtwork),
      size: size,
      onPressed: onPressed,
    );
  }
}
