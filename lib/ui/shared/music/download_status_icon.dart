import 'package:flutter/material.dart';

import 'package:phonolite_app/data/models/downloads/download_status.dart';
import 'package:phonolite_app/ui/shared/design_system/icons/phonolite_icon.dart';
import 'package:phonolite_app/ui/shared/design_system/icons/phonolite_icons.dart';
import 'package:phonolite_app/ui/shared/design_system/theme/obsidian_palette.dart';

/// The passive download indicator. Download actions use their own controls.
class DownloadStatusIcon extends StatelessWidget {
  final OfflineDownloadStatus status;
  final double? progress;
  final double? size;
  final bool announce;

  const DownloadStatusIcon({super.key, required this.status, this.progress, this.size, this.announce = true});

  ({String label, IconData glyph, Color color}) get _appearance => switch (status) {
    OfflineDownloadStatus.queued => (
      label: 'Queued download',
      glyph: PhonoliteIcons.clock,
      color: ObsidianPalette.textMuted,
    ),
    OfflineDownloadStatus.preparing => (
      label: 'Preparing download',
      glyph: PhonoliteIcons.hourglass,
      color: ObsidianPalette.textMuted,
    ),
    OfflineDownloadStatus.downloading => (
      label: 'Downloading',
      glyph: PhonoliteIcons.download,
      color: ObsidianPalette.gold,
    ),
    OfflineDownloadStatus.paused => (
      label: 'Download paused',
      glyph: PhonoliteIcons.circlePause,
      color: ObsidianPalette.textMuted,
    ),
    OfflineDownloadStatus.validating => (
      label: 'Validating download',
      glyph: PhonoliteIcons.search,
      color: ObsidianPalette.textMuted,
    ),
    OfflineDownloadStatus.downloaded => (
      label: 'Downloaded',
      glyph: PhonoliteIcons.circleCheck,
      color: ObsidianPalette.gold,
    ),
    OfflineDownloadStatus.removing => (
      label: 'Removing download',
      glyph: PhonoliteIcons.hourglass,
      color: ObsidianPalette.textMuted,
    ),
    OfflineDownloadStatus.failed => (
      label: 'Download failed',
      glyph: PhonoliteIcons.circleAlert,
      color: ObsidianPalette.danger,
    ),
    OfflineDownloadStatus.corrupt => (
      label: 'Download corrupt',
      glyph: PhonoliteIcons.circleAlert,
      color: ObsidianPalette.danger,
    ),
    OfflineDownloadStatus.canceled => (
      label: 'Download canceled',
      glyph: PhonoliteIcons.circleX,
      color: ObsidianPalette.danger,
    ),
  };

  @override
  Widget build(BuildContext context) {
    final appearance = _appearance;
    final dimension = size ?? IconTheme.of(context).size ?? 22;
    final showProgress =
        status == OfflineDownloadStatus.downloading && (progress != null || !MediaQuery.disableAnimationsOf(context));

    return Semantics(
      label: announce ? appearance.label : null,
      child: ExcludeSemantics(
        child: showProgress
            ? SizedBox.square(
                dimension: dimension,
                child: CircularProgressIndicator(
                  value: progress?.clamp(0.0, 1.0).toDouble(),
                  strokeWidth: dimension / 12,
                  color: appearance.color,
                  backgroundColor: ObsidianPalette.textMuted.withValues(alpha: 0.3),
                ),
              )
            : PhonoliteIcon(appearance.glyph, size: dimension, color: appearance.color),
      ),
    );
  }
}
