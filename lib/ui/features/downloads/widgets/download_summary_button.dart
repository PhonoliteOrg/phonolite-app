import 'package:flutter/widgets.dart';

import 'package:phonolite_app/data/models/downloads/download_status.dart';
import 'package:phonolite_app/ui/shared/design_system/controls/tech_button.dart';
import 'package:phonolite_app/ui/shared/design_system/icons/phonolite_icons.dart';
import 'package:phonolite_app/ui/shared/design_system/icons/reload_icon.dart';
import 'package:phonolite_app/ui/shared/music/download_status_icon.dart';

class DownloadSummaryButton extends StatelessWidget {
  final String label;
  final OfflineDownloadStatus? status;
  final double progress;
  final bool iconOnly;
  final VoidCallback? onTap;

  const DownloadSummaryButton({
    super.key,
    required this.label,
    required this.status,
    required this.progress,
    required this.iconOnly,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final status = this.status;
    final Widget? icon;
    if (onTap != null) {
      final retry = status == OfflineDownloadStatus.failed || status == OfflineDownloadStatus.corrupt;
      icon = retry ? const ReloadIcon() : null;
    } else {
      icon = status == null ? null : DownloadStatusIcon(status: status, progress: progress, announce: false);
    }

    return TechButton(
      label: label,
      tooltip: label,
      iconOnly: iconOnly,
      icon: icon == null ? PhonoliteIcons.download : null,
      iconWidget: icon,
      onTap: onTap,
    );
  }
}
