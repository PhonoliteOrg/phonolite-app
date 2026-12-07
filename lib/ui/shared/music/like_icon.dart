import 'package:flutter/widgets.dart';

import 'package:phonolite_app/ui/shared/design_system/icons/svg_asset_icon.dart';

class LikeIcon extends StatelessWidget {
  final bool isLiked;

  const LikeIcon({super.key, required this.isLiked});

  @override
  Widget build(BuildContext context) {
    return SvgAssetIcon(
      assetName: isLiked ? 'assets/icons/phonolite/like-filled.svg' : 'assets/icons/phonolite/like.svg',
    );
  }
}
