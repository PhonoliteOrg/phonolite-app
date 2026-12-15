import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Paints a glyph from the Phonolite icon font, aligned to the physical pixel grid.
///
/// The font is compiled from the bundled SVGs by `tools/build_icon_font.py`. Glyphs rather than SVG paths keep edges
/// smooth on every renderer: Impeller antialiases paths with 4x MSAA only, while text glyphs get full coverage
/// antialiasing. [Icon] supplies theme size, color, opacity, shadows, text scaling, mirroring and the excluded
/// artwork semantics.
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
    return _PixelAlignedArtwork(
      pixelRatio: MediaQuery.maybeDevicePixelRatioOf(context) ?? View.of(context).devicePixelRatio,
      child: super.build(context),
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
