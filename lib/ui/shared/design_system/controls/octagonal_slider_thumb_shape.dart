import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// An eight-sided thumb sized across its flat edges.
class OctagonalSliderThumbShape extends SliderComponentShape {
  final double radius;

  const OctagonalSliderThumbShape({required this.radius});

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) => Size.fromRadius(radius);

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    final halfSide = radius * (math.sqrt2 - 1);
    final left = center.dx - radius;
    final right = center.dx + radius;
    final top = center.dy - radius;
    final bottom = center.dy + radius;
    final path = Path()
      ..addPolygon([
        Offset(center.dx - halfSide, top),
        Offset(center.dx + halfSide, top),
        Offset(right, center.dy - halfSide),
        Offset(right, center.dy + halfSide),
        Offset(center.dx + halfSide, bottom),
        Offset(center.dx - halfSide, bottom),
        Offset(left, center.dy + halfSide),
        Offset(left, center.dy - halfSide),
      ], true);

    // Flutter supplies both thumb colors and animates enabledness and pressing separately.
    final color = Color.lerp(sliderTheme.disabledThumbColor, sliderTheme.thumbColor, enableAnimation.value)!;
    final elevation = lerpDouble(1, 6, activationAnimation.value)!;
    final canvas = context.canvas;
    if (!kDebugMode || !debugDisableShadows) {
      canvas.drawShadow(path, Colors.black, elevation, true);
    }
    canvas.drawPath(path, Paint()..color = color);
  }
}
