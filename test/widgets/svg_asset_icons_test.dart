import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:phonolite_app/data/models/playback/playback_repeat_mode.dart';
import 'package:phonolite_app/data/models/playback/shuffle_mode.dart';
import 'package:phonolite_app/ui/features/listening_stats/widgets/stats_history_status.dart';
import 'package:phonolite_app/ui/features/playback/widgets/components/playback_mode_button.dart';
import 'package:phonolite_app/ui/shared/design_system/controls/obsidian_widgets.dart';
import 'package:phonolite_app/ui/shared/design_system/controls/tech_button_variant.dart';
import 'package:phonolite_app/ui/shared/design_system/icons/edit_icon.dart';
import 'package:phonolite_app/ui/shared/design_system/icons/list_clear_icon.dart';
import 'package:phonolite_app/ui/shared/design_system/icons/phonolite_icon.dart';
import 'package:phonolite_app/ui/shared/design_system/icons/phonolite_icons.dart';
import 'package:phonolite_app/ui/shared/design_system/icons/playlist_add_icon.dart';
import 'package:phonolite_app/ui/shared/design_system/icons/playlist_edit_icon.dart';
import 'package:phonolite_app/ui/shared/design_system/icons/playlist_icon.dart';
import 'package:phonolite_app/ui/shared/design_system/icons/reload_icon.dart';
import 'package:phonolite_app/ui/shared/design_system/icons/server_icon.dart';
import 'package:phonolite_app/ui/shared/design_system/icons/stats_icon.dart';
import 'package:phonolite_app/ui/shared/design_system/icons/svg_asset_icon.dart';
import 'package:phonolite_app/ui/shared/design_system/modals/obsidian_modal_scope.dart';
import 'package:phonolite_app/ui/shared/design_system/theme/obsidian_palette.dart';
import 'package:phonolite_app/ui/shared/music/like_icon_button.dart';

import '../support/widget_test_helpers.dart';

void main() {
  setUpAll(loadBundledFonts);

  const icons = {
    'playlist': PlaylistIcon(),
    'playlist add': PlaylistAddIcon(),
    'playlist edit': PlaylistEditIcon(),
    'stats': StatsIcon(),
    'stats device reset': StatsIcon.deviceReset(),
    'stats account reset': StatsIcon.accountReset(),
    'server': ServerIcon(),
    'reload': ReloadIcon(),
    'edit': EditIcon(),
    'clear list': ListClearIcon(),
    'remove from list': SvgAssetIcon(assetName: 'assets/icons/phonolite/list-minus.svg'),
    'remove': SvgAssetIcon(assetName: 'assets/icons/phonolite/minus.svg'),
    'add image': SvgAssetIcon(assetName: 'assets/icons/phonolite/image-plus.svg'),
  };

  for (final entry in icons.entries) {
    testWidgets('${entry.key} SVG loads and follows icon theme changes', (tester) async {
      const boundaryKey = ValueKey('icon');
      for (final theme in const [
        IconThemeData(size: 40, color: Color(0xFF3366CC), opacity: 0.5),
        IconThemeData(size: 24, color: Color(0xFFFF0000), opacity: 1),
      ]) {
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: Center(
              child: IconTheme(
                data: theme,
                child: RepaintBoundary(key: boundaryKey, child: entry.value),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final boundary = find.byKey(boundaryKey);
        expect(tester.getSize(boundary), Size.square(theme.size!));

        final pixels = await _capturePixels(tester, boundary);
        var brightest = 0;
        for (var offset = 0; offset < pixels.length; offset += 4) {
          if (pixels[offset + 3] > pixels[brightest + 3]) {
            brightest = offset;
          }
        }
        final color = theme.color!;
        expect(pixels[brightest], closeTo(color.r * 255, 2));
        expect(pixels[brightest + 1], closeTo(color.g * 255, 2));
        expect(pixels[brightest + 2], closeTo(color.b * 255, 2));
        expect(pixels[brightest + 3], closeTo(theme.opacity! * 255, 1));
      }
    });
  }

  testWidgets('server controls and listening history use their original cloud artwork', (tester) async {
    const cases = [
      (connected: true, enabled: true, syncing: false, asset: 'cloud-check'),
      (connected: true, enabled: true, syncing: true, asset: 'cloud-sync'),
      (connected: false, enabled: true, syncing: false, asset: 'cloud-off'),
      (connected: true, enabled: false, syncing: false, asset: 'cloud-off'),
    ];
    String artworkUnder(Type control) => tester
        .widget<SvgAssetIcon>(find.descendant(of: find.byType(control), matching: find.byType(SvgAssetIcon)))
        .assetName;
    IconData? glyphUnder(Type control) => tester
        .widget<PhonoliteIcon>(find.descendant(of: find.byType(control), matching: find.byType(PhonoliteIcon)))
        .icon;

    for (final example in cases) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Row(
              children: [
                const ServerIcon(),
                StatsHistoryStatus(
                  collectionEnabled: true,
                  hasAccount: true,
                  connected: example.connected,
                  serverEnabled: example.enabled,
                  syncing: example.syncing,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(artworkUnder(ServerIcon), 'assets/icons/tabler/cloud.svg');
      expect(glyphUnder(StatsHistoryStatus), PhonoliteIcons.glyphs['assets/icons/lucide/${example.asset}.svg']);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('stock and custom outlines share one stroke weight across display scales', (tester) async {
    const plus = ValueKey('plus');
    const minus = ValueKey('minus');
    const reset = ValueKey('device reset');
    const stats = ValueKey('stats');

    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: IconTheme(
            data: IconThemeData(size: 24, color: Color(0xFFFFFFFF)),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                RepaintBoundary(key: plus, child: PhonoliteIcon(PhonoliteIcons.plus)),
                RepaintBoundary(
                  key: minus,
                  child: SvgAssetIcon(assetName: 'assets/icons/phonolite/minus.svg'),
                ),
                RepaintBoundary(key: reset, child: StatsIcon.deviceReset()),
                RepaintBoundary(key: stats, child: StatsIcon()),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Glyph rasterization boosts the contrast of partly covered edge pixels, so an edge straddling a pixel reads
    // heavier than its geometry: the monitor's half-unit keylines measure about 2.5 units at 1×. At 8× every
    // keyline below lands on a pixel boundary, so coverage there measures the artwork itself.
    const geometryScale = 8.0;
    for (final scale in [1.0, 1.25, 2.0, geometryScale]) {
      final width = (24 * scale).round();
      Future<double> coverage(Key key, double x, double fromY, double toY) async {
        final pixels = await _capturePixels(tester, find.byKey(key), pixelRatio: scale);
        final col = (x * scale).floor();
        var alpha = 0;
        for (var row = (fromY * scale).floor(); row < (toY * scale).ceil(); row++) {
          alpha += pixels[(row * width + col) * 4 + 3];
        }
        return alpha / 255 / scale;
      }

      final plusStroke = await coverage(plus, 7, 10, 14);
      final minusStroke = await coverage(minus, 7, 10, 14);
      expect(minusStroke, closeTo(plusStroke, .02), reason: 'plus and minus at $scale×');
      if (scale == scale.roundToDouble()) {
        expect(plusStroke, closeTo(2, .12), reason: 'plus width at $scale×');
      }

      final pixels = await _capturePixels(tester, find.byKey(stats), pixelRatio: scale);
      final row = (17 * scale).floor() * width;
      for (final center in [8.625, 15.375]) {
        expect(pixels[(row + (center * scale).floor()) * 4 + 3], 0, reason: 'clear Stats gap at $scale×');
      }

      if (scale == geometryScale) {
        final monitorStroke = await coverage(reset, 17, 10, 15);
        expect(monitorStroke, closeTo(plusStroke, .12), reason: 'monitor and plus');
        for (final (start, end) in [(2, 8), (9, 15), (16, 22)]) {
          var alpha = 0;
          for (var col = (start * scale).floor(); col < (end * scale).ceil(); col++) {
            alpha += pixels[(row + col) * 4 + 3];
          }
          expect(alpha / 255 / scale, closeTo(3.75, .12), reason: 'solid Stats bar');
        }
      }
    }
  });

  testWidgets('badge details paint at their specified weight and keep meaningful openings clear', (tester) async {
    const cases = [
      (
        icon: PlaylistAddIcon(),
        solid: [Offset(19, 17.875), Offset(17.875, 14.5)],
        clear: [Offset(19, 18.125), Offset(18.125, 14.5)],
      ),
      (
        icon: SvgAssetIcon(assetName: 'assets/icons/phonolite/list-minus.svg'),
        solid: [Offset(19, 17.875)],
        clear: [Offset(19, 18.125)],
      ),
      (
        icon: StatsIcon(),
        solid: [Offset(4.25, 17), Offset(12, 8), Offset(19.75, 12)],
        clear: [Offset(8, 16), Offset(16, 16)],
      ),
      (
        icon: StatsIcon.deviceReset(),
        solid: [Offset(4.25, 16), Offset(11, 8), Offset(17.75, 8.25)],
        clear: [Offset(7.5, 16), Offset(17, 15.5)],
      ),
      (
        icon: StatsIcon.accountReset(),
        solid: [Offset(4.25, 16), Offset(11, 8), Offset(17.75, 8.25), Offset(17, 14)],
        clear: [Offset(7.5, 16)],
      ),
      (
        icon: SvgAssetIcon(assetName: 'assets/icons/phonolite/image-plus.svg'),
        solid: [Offset(8, 8)],
        clear: [Offset(12, 7)],
      ),
      (icon: PlaylistEditIcon(), solid: [Offset(18, 16)], clear: [Offset(10, 16)]),
    ];
    const boundary = ValueKey('icon');
    const size = 24;
    const ratio = 4;

    for (final example in cases) {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: IconTheme(
              data: const IconThemeData(size: 24, color: Color(0xFFFFFFFF)),
              child: RepaintBoundary(key: boundary, child: example.icon),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final pixels = await _capturePixels(tester, find.byKey(boundary), pixelRatio: ratio.toDouble());
      int alphaAt(Offset point) {
        final x = (point.dx * ratio).floor();
        final y = (point.dy * ratio).floor();
        return pixels[(y * size * ratio + x) * 4 + 3];
      }

      for (final point in example.solid) {
        expect(alphaAt(point), 255, reason: '${example.icon.runtimeType} should paint at $point');
      }
      for (final point in example.clear) {
        expect(alphaAt(point), 0, reason: '${example.icon.runtimeType} should keep $point clear');
      }
    }
  });

  testWidgets('playlist lines have matching pixel coverage at the default sidebar size', (tester) async {
    const boundary = ValueKey('playlist sidebar');
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: RepaintBoundary(
            key: boundary,
            child: ObsidianNavIcon(icon: const PlaylistIcon(), isSelected: true, label: 'Playlists', onTap: () {}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final finder = find.byKey(boundary);
    final pixels = await _capturePixels(tester, finder);
    final width = tester.getSize(finder).width.toInt();
    final iconInset = (width - 32) ~/ 2;
    final column = iconInset + 7;

    List<int> strokeProfile(int center) => [
      for (var row = iconInset + center - 2; row < iconInset + center + 2; row++)
        pixels[(row * width + column) * 4 + 3],
    ];

    final first = strokeProfile(4);
    expect(first, contains(255));
    for (final center in [11, 18]) {
      final next = strokeProfile(center);
      for (var i = 0; i < first.length; i++) {
        expect(next[i], closeTo(first[i], 1), reason: 'stroke coverage at y=$center');
      }
    }
  });

  testWidgets('like states share a painted center and the liked heart fills its interior', (tester) async {
    const key = ValueKey('heart');
    Rect? outline;
    for (final liked in [false, true]) {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: RepaintBoundary(
              key: key,
              child: LikeIconButton(isLiked: liked, size: 40),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final finder = find.byKey(key);
      final pixels = await _capturePixels(tester, finder);
      final dimension = tester.getSize(finder).width.toInt();
      final center = dimension ~/ 2;
      final centerAlpha = pixels[(center * dimension + center) * 4 + 3];
      expect(centerAlpha > 100, liked);
      final bounds = await _paintedBounds(tester, finder);
      if (liked) {
        expect(bounds, outline);
        expect(bounds.center.dx, closeTo(dimension / 2, 0.25));
        expect(bounds.center.dy, closeTo(dimension / 2, 0.25));
      } else {
        outline = bounds;
      }
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('repeat-one paints a numeral inside its loop', (tester) async {
    const key = ValueKey('repeat icon');
    for (final mode in [PlaybackRepeatMode.off, PlaybackRepeatMode.one]) {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: RepaintBoundary(
              key: key,
              child: PlaybackModeButton.repeat(mode: mode, size: 24),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final finder = find.byKey(key);
      const pixelRatio = 4.0;
      final pixels = await _capturePixels(tester, finder, pixelRatio: pixelRatio);
      final width = tester.getSize(finder).width.toInt();
      final inset = (width - 24) / 2;
      final x = ((12.25 + inset) * pixelRatio).floor();
      final y = ((12.5 + inset) * pixelRatio).floor();
      final active = mode == PlaybackRepeatMode.one;
      expect(pixels[(y * width * pixelRatio.toInt() + x) * 4 + 3] > 90, active);
      expect(tester.widget<ObsidianHudIconButton>(find.byType(ObsidianHudIconButton)).toggled, active);
    }
  });

  testWidgets('Shuffle uses the original Lucide arrows in every mode', (tester) async {
    for (final mode in ShuffleMode.values) {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: PlaybackModeButton.shuffle(mode: mode, size: 22, onPressed: () {}),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final active = mode != ShuffleMode.off;
      final button = tester.widget<ObsidianHudIconButton>(find.byType(ObsidianHudIconButton));
      final glyph = tester.widget<PhonoliteIcon>(find.byType(PhonoliteIcon));
      expect(glyph.icon, PhonoliteIcons.glyphs['assets/icons/lucide/shuffle.svg'], reason: mode.name);
      expect(glyph.color, active ? ObsidianPalette.gold : ObsidianPalette.textMuted, reason: mode.name);
      expect(button.toggled, active, reason: mode.name);
    }
  });

  testWidgets('destructive HUD icons use the danger foreground at rest', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: ObsidianHudIconButton(
            semanticLabel: 'Delete',
            icon: PhonoliteIcons.trash2,
            variant: TechButtonVariant.danger,
            onPressed: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.widget<Icon>(find.byIcon(PhonoliteIcons.trash2)).color, ObsidianPalette.danger);
  });

  testWidgets('SVGs align to the physical pixel grid and caption lines keep a solid core', (tester) async {
    const key = ValueKey('icon raster');
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    tester.view.physicalSize = const Size(160, 128);

    for (final scale in [1.0, 1.25, 1.5, 2.0]) {
      tester.view.devicePixelRatio = scale;
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: RepaintBoundary(
            key: key,
            child: Stack(
              children: [
                for (final (left, phase) in [(8, 0.0), (72, .4)])
                  Positioned(
                    left: (left + phase) / scale,
                    top: (8 + phase) / scale,
                    child: const PhonoliteIcon(PhonoliteIcons.plus, size: 24),
                  ),
                Positioned(
                  left: 7.9 / scale,
                  top: 71.7 / scale,
                  child: const SvgAssetIcon(assetName: 'assets/icons/phonolite/window-maximize.svg', size: 14),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final boundary = find.byKey(key);
      final pixels = await _capturePixels(tester, boundary, pixelRatio: scale);
      final width = (tester.getSize(boundary).width * scale).ceil();
      int alphaAt(int x, int y) => pixels[(y * width + x) * 4 + 3];
      final extent = (24 * scale).ceil();
      List<int> plusMask(int left) => [
        for (var row = 0; row < extent; row++)
          for (var col = 0; col < extent; col++) alphaAt(left + col, 8 + row),
      ];
      final reference = plusMask(8);
      expect(reference, contains(255));
      expect(plusMask(72), reference, reason: 'the same outline has the same coverage at $scale×');

      final middle = (72 + 7 * scale).floor();
      for (final (start, end) in [(0, 7), (7, 14)]) {
        final edgeAlphas = [
          for (var col = (8 + start * scale).floor(); col < (8 + end * scale).ceil(); col++) alphaAt(col, middle),
        ];
        expect(edgeAlphas, contains(255), reason: 'both maximize strokes have solid pixels at $scale×');
      }
    }
  });

  testWidgets('caption glyphs share a painted width at 14 pixels', (tester) async {
    const key = ValueKey('caption');
    for (final glyph in ['minimize', 'maximize', 'restore', 'close']) {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: RepaintBoundary(
              key: key,
              child: SvgAssetIcon(assetName: 'assets/icons/phonolite/window-$glyph.svg', size: 14),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final bounds = await _paintedBounds(tester, find.byKey(key));
      expect(bounds.width, closeTo(10, 0.25), reason: glyph);
      expect(bounds.height, closeTo(glyph == 'minimize' ? 1.5 : 10, 0.25), reason: glyph);
      expect(bounds.center.dx, closeTo(7, 0.25), reason: glyph);
    }
  });

  for (final width in [390.0, 1280.0]) {
    testWidgets('playlist composite follows its keylines beside playback controls at width $width', (tester) async {
      final size = width < 820 ? 22.0 : 26.0;
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: MediaQuery(
            data: MediaQueryData(size: Size(width, 800)),
            child: Theme(
              data: ThemeData(platform: defaultTargetPlatform),
              child: ObsidianModalScope(
                builder: (context) => Center(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      RepaintBoundary(
                        key: const ValueKey('playlist'),
                        child: ObsidianHudIconButton(
                          semanticLabel: 'Add to playlist',
                          iconWidget: const PlaylistAddIcon(),
                          size: size,
                        ),
                      ),
                      RepaintBoundary(
                        key: const ValueKey('heart'),
                        child: LikeIconButton(isLiked: false, size: size),
                      ),
                      RepaintBoundary(
                        key: const ValueKey('device'),
                        child: ObsidianHudIconButton(
                          semanticLabel: 'Playback device',
                          icon: PhonoliteIcons.speaker,
                          size: size,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final painted = <String, Rect>{};
      final touchLayout = width < 820 || defaultTargetPlatform == TargetPlatform.android;
      final buttonSize = Size.square(touchLayout ? 48 : size + 16);
      for (final name in ['playlist', 'heart', 'device']) {
        final finder = find.byKey(ValueKey(name));
        expect(tester.getSize(finder), buttonSize);
        painted[name] = await _paintedBounds(tester, finder);
      }
      final playlist = painted['playlist']!;
      final expectedPlaylistExtent = size * 20.5 / 24;
      expect(playlist.width, closeTo(expectedPlaylistExtent, 0.5));
      expect(playlist.height, closeTo(expectedPlaylistExtent, 0.5));
      for (final name in ['heart', 'device']) {
        expect(
          painted[name]!.size.longestSide,
          closeTo(size * 22 / 24, 0.75),
          reason: '$name retains its full-size Lucide outline',
        );
      }
      expect(playlist.center.dx, closeTo(buttonSize.width / 2, 0.75));
      expect(playlist.center.dy, closeTo(buttonSize.height / 2, 0.75));
      expect(tester.takeException(), isNull);
    }, variant: TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.android}));
  }

  testWidgets('SVG icon glow paints outside the icon without changing layout', (tester) async {
    const boundaryKey = ValueKey('glow');
    const iconKey = ValueKey('reload');
    for (final highlighted in [false, true]) {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: RepaintBoundary(
              key: boundaryKey,
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: IconTheme(
                  data: IconThemeData(
                    size: 24,
                    color: const Color(0xFFFF0000),
                    shadows: [
                      if (highlighted) const Shadow(color: Color(0xFF00FF00), offset: Offset(16, 0), blurRadius: 4),
                    ],
                  ),
                  child: const ReloadIcon(key: iconKey),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byKey(iconKey)), const Size.square(24));
      final pixels = await _capturePixels(tester, find.byKey(boundaryKey));
      var glowOutsideIcon = false;
      for (var y = 0; y < 72; y++) {
        for (var x = 48; x < 72; x++) {
          final offset = (y * 72 + x) * 4;
          if (pixels[offset + 1] > 200 && pixels[offset + 3] > 5) {
            glowOutsideIcon = true;
          }
        }
      }
      expect(glowOutsideIcon, highlighted);
    }
  });

  testWidgets('Stats keeps its explicit size inside a larger icon theme', (tester) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: IconTheme(data: IconThemeData(size: 40), child: StatsIcon(size: 20)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(StatsIcon)), const Size.square(20));
    expect(tester.takeException(), isNull);
  });
}

Future<Uint8List> _capturePixels(WidgetTester tester, Finder finder, {double pixelRatio = 1}) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(finder);
  return (await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: pixelRatio);
    try {
      final data = (await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba))!;
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    } finally {
      image.dispose();
    }
  }))!;
}

Future<Rect> _paintedBounds(WidgetTester tester, Finder finder) async {
  const pixelRatio = 4.0;
  final pixels = await _capturePixels(tester, finder, pixelRatio: pixelRatio);
  final size = tester.getSize(finder);
  final width = (size.width * pixelRatio).ceil();
  final height = (size.height * pixelRatio).ceil();
  var left = width;
  var top = height;
  var right = 0;
  var bottom = 0;
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      if (pixels[(y * width + x) * 4 + 3] < 32) continue;
      if (x < left) left = x;
      if (y < top) top = y;
      if (x > right) right = x;
      if (y > bottom) bottom = y;
    }
  }
  return Rect.fromLTRB(left / pixelRatio, top / pixelRatio, (right + 1) / pixelRatio, (bottom + 1) / pixelRatio);
}
