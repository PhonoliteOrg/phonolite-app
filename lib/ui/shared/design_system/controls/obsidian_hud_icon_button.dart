import 'package:flutter/material.dart';

import 'package:phonolite_app/ui/shared/design_system/icons/phonolite_icon.dart';
import 'package:phonolite_app/ui/shared/design_system/controls/tech_button_variant.dart';
import 'package:phonolite_app/ui/shared/design_system/interaction/pointer_interaction.dart';
import 'package:phonolite_app/ui/shared/design_system/modals/obsidian_modal_scope.dart';
import 'package:phonolite_app/ui/shared/design_system/theme/color_opacity.dart';
import 'package:phonolite_app/ui/shared/design_system/theme/obsidian_palette.dart';

/// An icon-only HUD control. [semanticLabel] is its accessible name; [toggled] reports an on/off
/// state for toggle controls such as shuffle, repeat or like, and stays null for plain actions.
class ObsidianHudIconButton extends StatefulWidget {
  static const iconPadding = EdgeInsets.all(8);

  final IconData? icon;
  final Widget? iconWidget;
  final bool isActive;
  final TechButtonVariant variant;
  final double size;
  final VoidCallback? onPressed;
  final String semanticLabel;
  final bool? toggled;

  const ObsidianHudIconButton({
    super.key,
    required this.semanticLabel,
    this.toggled,
    this.icon,
    this.iconWidget,
    this.isActive = false,
    this.variant = TechButtonVariant.standard,
    this.size = 26,
    this.onPressed,
  }) : assert((icon == null) != (iconWidget == null));

  @override
  State<ObsidianHudIconButton> createState() => _ObsidianHudIconButtonState();
}

class _ObsidianHudIconButtonState extends State<ObsidianHudIconButton> with PointerInteraction<ObsidianHudIconButton> {
  static const Duration _transition = Duration(milliseconds: 200);

  @override
  bool get interactionEnabled => widget.onPressed != null;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final danger = widget.variant == TechButtonVariant.danger;
    final accent = danger ? ObsidianPalette.danger : ObsidianPalette.gold;
    final highlight = enabled && (widget.isActive || hovered || pressed);
    final double glowOpacity;

    if (!enabled) {
      glowOpacity = 0.0;
    } else if (hovered) {
      glowOpacity = 0.7;
    } else {
      glowOpacity = widget.isActive ? 0.35 : 0.0;
    }

    final idleColor = danger ? ObsidianPalette.danger : ObsidianPalette.textMuted;
    final foreground = enabled ? (highlight ? accent : idleColor) : ObsidianPalette.textMuted.withByteOpacity(0.6);

    return pointerRegion(
      onTap: widget.onPressed,
      behavior: HitTestBehavior.opaque,
      semanticLabel: widget.semanticLabel,
      toggled: widget.toggled,
      child: Container(
        constraints: ObsidianModalScope.usesTouchTargets(context)
            ? const BoxConstraints(minWidth: 48, minHeight: 48)
            : null,
        padding: ObsidianHudIconButton.iconPadding,
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(end: glowOpacity),
          duration: _transition,
          curve: Curves.easeOut,
          builder: (context, animatedGlow, child) {
            return TweenAnimationBuilder<Color?>(
              tween: ColorTween(end: foreground),
              duration: _transition,
              curve: Curves.easeOut,
              builder: (context, animatedColor, _) {
                final shadows = [
                  if (animatedGlow > 0) Shadow(color: accent.withByteOpacity(animatedGlow), blurRadius: 10),
                ];

                if (widget.iconWidget != null) {
                  // Keep SVG artwork at the icon size inside touch targets.
                  return Center(
                    widthFactor: 1,
                    heightFactor: 1,
                    child: IconTheme.merge(
                      data: IconThemeData(color: animatedColor, size: widget.size, shadows: shadows),
                      child: widget.iconWidget!,
                    ),
                  );
                }

                return PhonoliteIcon(widget.icon, color: animatedColor, size: widget.size, shadows: shadows);
              },
            );
          },
        ),
      ),
    );
  }
}
