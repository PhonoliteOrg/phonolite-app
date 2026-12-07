import 'package:flutter/material.dart';

import 'package:phonolite_app/ui/shared/design_system/controls/obsidian_hud_icon_button.dart';
import 'package:phonolite_app/ui/shared/music/like_icon.dart';

class LikeIconButton extends StatelessWidget {
  final bool isLiked;
  final VoidCallback? onPressed;
  final double size;

  const LikeIconButton({super.key, required this.isLiked, this.size = 26, this.onPressed});

  @override
  Widget build(BuildContext context) {
    return ObsidianHudIconButton(
      semanticLabel: isLiked ? 'Unlike' : 'Like',
      toggled: isLiked,
      iconWidget: LikeIcon(isLiked: isLiked),
      isActive: isLiked,
      onPressed: onPressed,
      size: size,
    );
  }
}
