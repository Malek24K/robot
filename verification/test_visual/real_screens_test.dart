// Actual Flutter screen captures. Sample session values are test-only.
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vimo/features/appearance/domain/entities/theme_preference.dart';
import '../test/support/visual_fixture.dart';

Future<void> loadFonts() async {
  for (final entry in {
    'MaterialIcons': ['fonts/MaterialIcons-Regular.otf'],
    'VimoArabic': [
      'assets/fonts/NotoSansArabic-Regular.ttf',
      'assets/fonts/NotoSansArabic-Bold.ttf',
    ],
    'VimoLatin': [
      'assets/fonts/NotoSans-Regular.ttf',
      'assets/fonts/NotoSans-Bold.ttf',
    ],
  }.entries) {
    final font = FontLoader(entry.key);
    for (final file in entry.value) {
      font.addFont(rootBundle.load(file));
    }
    await font.load();
  }
}

void main() {
  testWidgets('actual Arabic screens light and dark, mobile and narrow', (
    tester,
  ) async {
    final previousShadows = debugDisableShadows;
    debugDisableShadows = false;
    addTearDown(() => debugDisableShadows = previousShadows);
    tester.view.physicalSize = const Size(412, 1000);
    tester.view.devicePixelRatio = 1;
    tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
        FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(
      tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
    );
    await tester.runAsync(loadFonts);
    final dir = Directory('../preview')..createSync(recursive: true);
    for (final theme in [ThemePreference.dark, ThemePreference.light]) {
      final fixture = VisualFixture(theme: theme);
      await fixture.initialize();
      final boundary = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(key: boundary, child: fixture.build()),
      );
      await tester.runAsync(
        () => precacheImage(
          const AssetImage('assets/branding/vimo_mark.png'),
          boundary.currentContext!,
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      Future<void> save(String page) async {
        await tester.pump(const Duration(milliseconds: 500));
        expect(tester.takeException(), isNull);
        final box =
            boundary.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final img = await box.toImage(pixelRatio: 2.5);
          final bytes = (await img.toByteData(format: ui.ImageByteFormat.png))!;
          await File(
            '${dir.path}/${theme.name}_$page.png',
          ).writeAsBytes(bytes.buffer.asUint8List());
          img.dispose();
        });
      }

      await save('home');
      await tester.drag(find.byType(ListView).first, const Offset(0, -480));
      await tester.pump(const Duration(milliseconds: 500));
      await save('home_details');
      for (final entry in {1: 'focus', 2: 'routines', 3: 'robot'}.entries) {
        fixture.navigation.select(entry.key);
        await tester.pump(const Duration(milliseconds: 500));
        await save(entry.value);
        if (entry.key == 1) {
          await tester.ensureVisible(find.byKey(const ValueKey('focus-title')));
          await tester.pump(const Duration(milliseconds: 500));
          await save('focus_inputs');
        }
      }
      // Exercise layouts at 320 px and then large-text tablet navigation.
      debugPrint('CAPTURE: mobile saved ${theme.name}');
      tester.view.physicalSize = const Size(320, 850);
      for (var i = 0; i < 4; i++) {
        fixture.navigation.select(i);
        await tester.pump(const Duration(milliseconds: 500));
        expect(
          tester.takeException(),
          isNull,
          reason: '320px tab $i ${theme.name}',
        );
      }
      debugPrint('CAPTURE: narrow checked ${theme.name}');
      tester.view.physicalSize = const Size(1024, 1100);
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(NavigationRail), findsOneWidget);
      expect(tester.takeException(), isNull);
      debugPrint('CAPTURE: tablet checked ${theme.name}');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      debugPrint('CAPTURE: disposing ${theme.name}');
      await tester.runAsync(fixture.dispose);
      debugPrint('CAPTURE: done ${theme.name}');
      tester.view.physicalSize = const Size(412, 1000);
    }
  });
}
