import 'package:flutter/material.dart';

import 'package:phonolite_app/ui/shared/design_system/modals/obsidian_modal_list_row.dart';

class PlaybackPickerOption<T> extends StatelessWidget {
  final String title;

  /// A second line under the title, such as why the option is disabled.
  final String? subtitle;
  final T value;
  final bool enabled;
  final bool isSelected;

  const PlaybackPickerOption({
    super.key,
    required this.title,
    this.subtitle,
    required this.value,
    required this.isSelected,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) => ObsidianModalListRow(
    title: title,
    subtitle: subtitle,
    onTap: () => Navigator.of(context).pop<T>(value),
    enabled: enabled,
    isSelected: isSelected,
    touchTitleMaxLines: null,
  );
}
