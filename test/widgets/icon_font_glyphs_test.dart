import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:phonolite_app/ui/shared/design_system/icons/phonolite_icons.dart';
import 'package:phonolite_app/ui/shared/design_system/icons/svg_asset_icon.dart';

import '../support/widget_test_helpers.dart';

void main() {
  const size = 24.0;
  const pixelRatio = 4.0;
  const white = Color(0xFFFFFFFF);
  final sources = [
    for (final folder in ['lucide', 'phonolite', 'tabler'])
      for (final file in Directory('assets/icons/$folder').listSync().whereType<File>())
        if (file.path.endsWith('.svg')) file,
  ]..sort((a, b) => a.path.compareTo(b.path));
  String assetOf(File file) =>
      'assets/icons/${file.parent.uri.pathSegments.reversed.elementAt(1)}/${file.uri.pathSegments.last}';

  setUpAll(loadBundledFonts);

  test('every bundled icon SVG has a glyph in the icon font', () {
    expect(PhonoliteIcons.glyphs.keys.toSet(), {for (final file in sources) assetOf(file)});
  });

  for (final source in sources) {
    final asset = assetOf(source);

    testWidgets('$asset glyph paints its SVG artwork', (tester) async {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                RepaintBoundary(
                  key: const ValueKey('svg'),
                  child: SvgPicture.string(
                    source.readAsStringSync(),
                    width: size,
                    height: size,
                    colorFilter: const ColorFilter.mode(white, BlendMode.srcIn),
                  ),
                ),
                RepaintBoundary(
                  key: const ValueKey('glyph'),
                  child: IconTheme(
                    data: const IconThemeData(size: size, color: white),
                    child: SvgAssetIcon(assetName: asset),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final svg = await _coverage(tester, const ValueKey('svg'), pixelRatio);
      final glyph = await _coverage(tester, const ValueKey('glyph'), pixelRatio);
      expect(glyph.length, svg.length);

      // Glyph rasterization boosts the contrast of partly covered edge pixels, so edges can land one capture
      // pixel (a quarter of a logical pixel) apart. A missing, extra or shifted part leaves covered pixels
      // with nothing covered in the other rendering's neighborhood.
      expect(_unmatched(svg, glyph), isEmpty, reason: 'covered in the SVG only');
      expect(_unmatched(glyph, svg), isEmpty, reason: 'covered in the glyph only');
      expect(tester.takeException(), isNull);
    });
  }
}

/// Captures which pixels are at least half covered, in rows of the capture's width.
Future<List<List<bool>>> _coverage(WidgetTester tester, Key key, double pixelRatio) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
  return (await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: pixelRatio);
    try {
      final data = (await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba))!;
      return [
        for (var y = 0; y < image.height; y++)
          [for (var x = 0; x < image.width; x++) data.getUint8((y * image.width + x) * 4 + 3) >= 128],
      ];
    } finally {
      image.dispose();
    }
  }))!;
}

/// Lists covered pixels of [covered] with no covered pixel of [other] at or beside them.
List<(int, int)> _unmatched(List<List<bool>> covered, List<List<bool>> other) {
  bool otherNear(int x, int y) {
    for (var dy = -1; dy <= 1; dy++) {
      for (var dx = -1; dx <= 1; dx++) {
        final row = y + dy;
        final col = x + dx;
        if (row >= 0 && row < other.length && col >= 0 && col < other[row].length && other[row][col]) {
          return true;
        }
      }
    }
    return false;
  }

  return [
    for (var y = 0; y < covered.length; y++)
      for (var x = 0; x < covered[y].length; x++)
        if (covered[y][x] && !otherNear(x, y)) (x, y),
  ];
}
