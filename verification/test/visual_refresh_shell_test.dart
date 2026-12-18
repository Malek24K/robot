import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vimo/features/appearance/domain/entities/theme_preference.dart';
import 'package:vimo/features/home/presentation/widgets/achievement_panel.dart';
import 'package:vimo/features/robot/presentation/widgets/robot_expression_picker.dart';
import 'package:vimo/features/robot/presentation/widgets/robot_message_dialog.dart';
import 'package:vimo/features/session/domain/entities/app_session.dart';
import 'package:vimo/features/session/presentation/screens/vimo_app.dart';
import 'package:vimo/features/session/presentation/widgets/vimo_navigation.dart';

import 'support/visual_fixture.dart';

void _viewport(WidgetTester tester, Size size, {double scale = 1}) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
}

Future<void> _pump(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(seconds: 1));
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      finder,
      250,
      scrollable: find.byType(Scrollable).first,
      maxScrolls: 40,
    );
  }
  await tester.ensureVisible(finder);
  await tester.pump(const Duration(milliseconds: 100));
  await tester.tap(finder);
  await _pump(tester);
}

Finder _tabLabel(String label) => find.descendant(
  of: find.byType(VimoNavigation),
  matching: find.text(label),
);

Finder _input(String key) => find.descendant(
  of: find.byKey(ValueKey(key)),
  matching: find.byType(EditableText),
);

Future<VisualFixture> _mount(WidgetTester tester, {AppSession? session}) async {
  final fixture = VisualFixture(session: session);
  await fixture.initialize();
  addTearDown(fixture.dispose);
  await tester.pumpWidget(fixture.build());
  await _pump(tester);
  return fixture;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    // Use the actual bundled Arabic font when checking Arabic text layout.
    for (final font in [
      (
        family: 'VimoArabic',
        regular: 'NotoSansArabic-Regular.ttf',
        bold: 'NotoSansArabic-Bold.ttf',
      ),
      (
        family: 'VimoLatin',
        regular: 'NotoSans-Regular.ttf',
        bold: 'NotoSans-Bold.ttf',
      ),
    ]) {
      final loader = FontLoader(font.family)
        ..addFont(rootBundle.load('assets/fonts/${font.regular}'))
        ..addFont(rootBundle.load('assets/fonts/${font.bold}'));
      await loader.load();
    }
  });

  testWidgets(
    'real RTL four-tab shell retains the focus draft across theme and tablet layout changes',
    (tester) async {
      _viewport(tester, const Size(390, 1000));
      final fixture = await _mount(tester);
      expect(
        Directionality.of(tester.element(find.byType(VimoShell))),
        TextDirection.rtl,
      );
      final homeX = tester.getCenter(_tabLabel('الرئيسية')).dx;
      final focusX = tester.getCenter(_tabLabel('التركيز')).dx;
      final routinesX = tester.getCenter(_tabLabel('روتيني')).dx;
      final robotX = tester.getCenter(_tabLabel('روبوتي')).dx;
      expect(
        homeX > focusX && focusX > routinesX && routinesX > robotX,
        isTrue,
      );
      const icons = [
        Icons.home_outlined,
        Icons.timelapse_outlined,
        Icons.calendar_month_outlined,
        Icons.smart_toy_outlined,
      ];
      for (final index in [3, 2, 1, 0]) {
        await _tap(
          tester,
          find.descendant(
            of: find.byType(VimoNavigation),
            matching: find.byIcon(icons[index]),
          ),
        );
        expect(fixture.navigation.state, index);
      }
      await _tap(tester, _tabLabel('التركيز'));
      await tester.ensureVisible(_input('focus-title'));
      await tester.enterText(_input('focus-title'), 'جلسة محفوظة');
      await tester.enterText(_input('focus-minutes'), '37');
      await tester.enterText(_input('focus-break'), '7');
      await fixture.appearance.select(ThemePreference.light);
      await _pump(tester);
      expect(
        Theme.of(tester.element(find.byType(VimoShell))).brightness,
        Brightness.light,
      );
      tester.view.physicalSize = const Size(1024, 1200);
      await _pump(tester);
      expect(find.byType(NavigationRail), findsOneWidget);
      expect(fixture.navigation.state, 1);
      expect(
        tester.widget<EditableText>(_input('focus-title')).controller.text,
        'جلسة محفوظة',
      );
      expect(
        tester.widget<EditableText>(_input('focus-minutes')).controller.text,
        '37',
      );
      await _tap(
        tester,
        find.descendant(
          of: find.byType(NavigationRail),
          matching: find.text('روتيني'),
        ),
      );
      expect(fixture.navigation.state, 2);
      await _tap(
        tester,
        find.descendant(
          of: find.byType(NavigationRail),
          matching: find.text('التركيز'),
        ),
      );
      tester.view.physicalSize = const Size(390, 1000);
      await _pump(tester);
      expect(find.byType(VimoNavigation), findsOneWidget);
      expect(
        tester.widget<EditableText>(_input('focus-break')).controller.text,
        '7',
      );
      expect(
        tester.widget<EditableText>(_input('focus-title')).controller.text,
        'جلسة محفوظة',
      );
      expect(fixture.repository.commands, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    '320px 2x home keeps unknown achievements honest and opens their explanation',
    (tester) async {
      _viewport(tester, const Size(320, 1000), scale: 2);
      final fixture = await _mount(tester, session: AppSession(loading: false));
      final achievements = find.byType(AchievementPanel);
      await tester.scrollUntilVisible(
        achievements,
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await _pump(tester);
      expect(
        find.descendant(of: achievements, matching: find.text('—')),
        findsNWidgets(2),
      );
      expect(
        find.descendant(of: achievements, matching: find.text('0')),
        findsOneWidget,
      );
      await _tap(tester, find.byTooltip('كيف تُحتسب الإنجازات؟'));
      expect(find.text('عن لوحة إنجازك'), findsOneWidget);
      await _tap(tester, find.text('فهمت'));
      expect(find.text('عن لوحة إنجازك'), findsNothing);
      expect(fixture.repository.commands, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    '320px 2x robot retains preview-only selection, explicit expression send and local-message payload',
    (tester) async {
      _viewport(tester, const Size(320, 1000), scale: 2);
      final fixture = await _mount(tester);
      await _tap(tester, _tabLabel('روبوتي'));
      final wink = find.descendant(
        of: find.byType(RobotExpressionPicker),
        matching: find.text('غمزة'),
      );
      await _tap(tester, wink);
      expect(fixture.repository.commands, isEmpty);
      await _tap(tester, find.text('إرسال تعبير «غمزة»'));
      expect(fixture.repository.commands, ['expression:wink']);
      await _tap(tester, find.text('كتابة رسالة'));
      expect(find.byType(RobotMessageDialog), findsOneWidget);
      await _tap(tester, find.text('إرسال الرسالة'));
      expect(fixture.repository.commands, ['expression:wink']);
      final input = find.descendant(
        of: find.byType(RobotMessageDialog),
        matching: find.byType(EditableText),
      );
      await tester.enterText(input, 'خطوة صغيرة اليوم');
      await _tap(tester, find.text('إرسال الرسالة'));
      expect(fixture.repository.commands, [
        'expression:wink',
        'message:خطوة صغيرة اليوم',
      ]);
      expect(find.byType(RobotMessageDialog), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
