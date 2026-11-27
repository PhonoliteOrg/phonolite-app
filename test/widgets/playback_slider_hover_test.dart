import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:phonolite_app/ui/features/playback/widgets/components/playback_progress_bar.dart';

void main() {
  testWidgets('seek thumb stays clear on hover, focus and drag while seeking still works', (tester) async {
    const overlayColor = Colors.amber;
    final seeks = <Duration>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PlaybackProgressBar(
            sliderTheme: const SliderThemeData(overlayColor: overlayColor),
            maxSeconds: 60,
            position: const Duration(seconds: 30),
            duration: const Duration(seconds: 60),
            animate: false,
            bufferedPositionSeconds: 30,
            onSeek: seeks.add,
            onSeekPreview: (_) {},
            enabled: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final slider = find.byType(Slider);
    final material = Material.of(tester.element(slider));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer();
    await mouse.moveTo(tester.getCenter(slider));
    await tester.pumpAndSettle();

    expect(material, isNot(paints..circle(color: overlayColor)));

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();

    expect(material, isNot(paints..circle(color: overlayColor)));

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(seeks.single.inSeconds, greaterThan(30));

    await mouse.down(tester.getCenter(slider));
    await mouse.moveBy(const Offset(100, 0));
    await tester.pumpAndSettle();

    expect(material, isNot(paints..circle(color: overlayColor)));

    await mouse.up();
    await tester.pumpAndSettle();
    expect(seeks, hasLength(2));
    expect(seeks.last.inSeconds, greaterThan(seeks.first.inSeconds));
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
}
