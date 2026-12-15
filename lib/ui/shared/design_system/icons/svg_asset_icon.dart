import 'package:flutter/widgets.dart';

import 'package:phonolite_app/ui/shared/design_system/icons/phonolite_icon.dart';
import 'package:phonolite_app/ui/shared/design_system/icons/phonolite_icons.dart';

/// A bundled icon SVG, painted from its glyph in the Phonolite icon font, that follows the surrounding icon theme.
class SvgAssetIcon extends StatelessWidget {
  final String assetName;
  final double? size;

  const SvgAssetIcon({super.key, required this.assetName, this.size});

  @override
  Widget build(BuildContext context) {
    final glyph = PhonoliteIcons.glyphs[assetName];
    if (glyph == null) {
      throw FlutterError('$assetName is not in the icon font. Run tools/build_icon_font.py after adding an icon SVG.');
    }

    return PhonoliteIcon(glyph, size: size);
  }
}
