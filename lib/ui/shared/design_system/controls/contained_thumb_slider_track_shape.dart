import 'package:flutter/material.dart';

/// A rounded track whose thumb travels only as far as keeps it inside the track.
///
/// Flutter's own shapes place the thumb's centre on the track ends, so at either extreme half the
/// thumb hangs past the track and hides how close the value is to the limit. Here the painted track
/// keeps Flutter's bounds while the thumb's centre stops one thumb radius short of each end, so its
/// edge meets the end of the track.
class ContainedThumbSliderTrackShape extends SliderTrackShape with BaseSliderTrackShape {
  // Paints over the full track bounds, which this shape narrows only for thumb travel.
  static const _painter = RoundedRectSliderTrackShape();

  const ContainedThumbSliderTrackShape();

  // Flutter positions the thumb, maps pointer input and places the secondary value along this rect.
  @override
  Rect getPreferredRect({
    required RenderBox parentBox,
    Offset offset = Offset.zero,
    required SliderThemeData sliderTheme,
    bool isEnabled = false,
    bool isDiscrete = false,
  }) {
    final track = _painter.getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
      isEnabled: isEnabled,
      isDiscrete: isDiscrete,
    );
    final thumbRadius = sliderTheme.thumbShape!.getPreferredSize(isEnabled, isDiscrete).width / 2;
    final inset = thumbRadius.clamp(0.0, track.width / 2);

    return Rect.fromLTRB(track.left + inset, track.top, track.right - inset, track.bottom);
  }

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required TextDirection textDirection,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isDiscrete = false,
    bool isEnabled = false,
  }) => _painter.paint(
    context,
    offset,
    parentBox: parentBox,
    sliderTheme: sliderTheme,
    enableAnimation: enableAnimation,
    textDirection: textDirection,
    thumbCenter: thumbCenter,
    secondaryOffset: secondaryOffset,
    isDiscrete: isDiscrete,
    isEnabled: isEnabled,
  );

  // Not reported as rounded: Flutter would then pull a thumb on a thick track further from the ends.
  @override
  bool get isRounded => false;
}
