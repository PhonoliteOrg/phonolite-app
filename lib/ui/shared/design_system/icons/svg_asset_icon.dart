import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// A bundled SVG icon that follows the surrounding icon theme.
class SvgAssetIcon extends StatelessWidget {
  final String assetName;
  final double? size;

  const SvgAssetIcon({super.key, required this.assetName, this.size});

  SvgPicture _picture(double dimension, Color color) {
    return SvgPicture.asset(
      assetName,
      width: dimension,
      height: dimension,
      colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
      excludeFromSemantics: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    final dimension = size ?? theme.size ?? 24;
    final color = theme.color ?? const Color(0xFF000000);

    final icon = _picture(dimension, color.withValues(alpha: color.a * (theme.opacity ?? 1)));
    final shadows = theme.shadows ?? const <Shadow>[];

    return _PixelAlignedArtwork(
      pixelRatio: MediaQuery.maybeDevicePixelRatioOf(context) ?? View.of(context).devicePixelRatio,
      child: shadows.isEmpty
          ? icon
          : SizedBox.square(
              dimension: dimension,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  for (final shadow in shadows)
                    Transform.translate(
                      offset: shadow.offset,
                      child: ImageFiltered(
                        enabled: shadow.blurRadius > 0,
                        imageFilter: ui.ImageFilter.blur(sigmaX: shadow.blurSigma, sigmaY: shadow.blurSigma),
                        child: _picture(dimension, shadow.color),
                      ),
                    ),
                  icon,
                ],
              ),
            ),
    );
  }
}

class _PixelAlignedArtwork extends SingleChildRenderObjectWidget {
  final double pixelRatio;

  const _PixelAlignedArtwork({required this.pixelRatio, required super.child});

  @override
  _RenderPixelAlignedArtwork createRenderObject(BuildContext context) => _RenderPixelAlignedArtwork(pixelRatio);

  @override
  void updateRenderObject(BuildContext context, _RenderPixelAlignedArtwork renderObject) {
    renderObject.pixelRatio = pixelRatio;
  }
}

class _RenderPixelAlignedArtwork extends RenderProxyBox {
  double _pixelRatio;

  _RenderPixelAlignedArtwork(this._pixelRatio);

  set pixelRatio(double value) {
    if (_pixelRatio == value) return;
    _pixelRatio = value;
    markNeedsPaint();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    // The root transform reports logical coordinates. Snap translated artwork only so
    // rotated and scaled icons retain the placement defined by their parent transform.
    final origin = MatrixUtils.getAsTranslation(getTransformTo(null));
    if (origin == null) {
      super.paint(context, offset);
      return;
    }

    final snappedOrigin =
        Offset((origin.dx * _pixelRatio).roundToDouble(), (origin.dy * _pixelRatio).roundToDouble()) / _pixelRatio;
    super.paint(context, offset + (snappedOrigin - origin));
  }
}
