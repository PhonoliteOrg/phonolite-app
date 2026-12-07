import 'package:flutter/widgets.dart';

import 'package:phonolite_app/ui/shared/design_system/icons/phonolite_icons.dart';
import 'package:phonolite_app/ui/shared/design_system/icons/svg_asset_icon.dart';

/// Paints Phonolite glyphs from the same SVG artwork as the custom icon families.
class PhonoliteIcon extends Icon {
  const PhonoliteIcon(
    super.icon, {
    super.key,
    super.size,
    super.color,
    super.shadows,
    super.semanticLabel,
    super.textDirection,
    super.applyTextScaling,
  });

  @override
  Widget build(BuildContext context) {
    final data = icon;
    if (data == null || data.fontFamily != PhonoliteIcons.fontFamily) {
      return super.build(context);
    }
    final name = PhonoliteIcons.svgNames[data.codePoint];
    if (name == null) {
      return super.build(context);
    }

    final theme = IconTheme.of(context);
    final dimension = size ?? theme.size ?? 24;
    final scalesWithText = applyTextScaling ?? theme.applyTextScaling ?? false;
    final resolvedSize = scalesWithText ? MediaQuery.textScalerOf(context).scale(dimension) : dimension;
    final assetName = name == 'heart' ? 'assets/icons/phonolite/like.svg' : 'assets/icons/lucide/$name.svg';
    Widget picture = SvgAssetIcon(assetName: assetName, size: resolvedSize);
    if (data.matchTextDirection && (textDirection ?? Directionality.of(context)) == TextDirection.rtl) {
      picture = Transform.flip(flipX: true, transformHitTests: false, child: picture);
    }

    // IconTheme.merge retains opacity while allowing callers to override tint and shadows.
    return Semantics(
      label: semanticLabel,
      child: IconTheme.merge(
        data: IconThemeData(color: color, shadows: shadows),
        child: SizedBox.square(
          dimension: resolvedSize,
          child: Center(child: picture),
        ),
      ),
    );
  }
}
