import '../../support/feature_harness.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:vimo/core/theme/app_theme.dart';
import 'package:vimo/features/session/domain/entities/app_session.dart';
import 'package:vimo/core/domain/entities/robot_models.dart';
import 'package:vimo/features/session/presentation/manager/app_bloc.dart';
import 'package:vimo/features/connection/presentation/screens/connection_screen.dart';
import 'package:vimo/features/connection/presentation/widgets/legacy_connection_form.dart';
import 'package:vimo/features/robot/presentation/screens/robot_screen.dart';
import '../../support/fake_feature_repositories.dart';

Widget shell(
  Widget child, {
  Brightness brightness = Brightness.light,
  GlobalKey<NavigatorState>? navigatorKey,
  double textScale = 1,
}) => MaterialApp(
  navigatorKey: navigatorKey,
  theme: vimoTheme(brightness),
  locale: const Locale('ar'),
  supportedLocales: const [Locale('ar'), Locale('en')],
  localizationsDelegates: GlobalMaterialLocalizations.delegates,
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(
      disableAnimations: true,
      textScaler: TextScaler.linear(textScale),
    ),
    child: child!,
  ),
  home: child,
);

Future<void> openAdvanced(WidgetTester tester) async {
  await tester.scrollUntilVisible(
    find.text('خيارات متقدمة'),
    400,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('خيارات متقدمة'));
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.byKey(const ValueKey('legacy-host')));
  await tester.pumpAndSettle();
}

Finder field(String key) => find.descendant(
  of: find.byKey(ValueKey(key)),
  matching: find.byType(EditableText),
);

void main() {
  testWidgets('two legacy forms own distinct GlobalKeys and visibility state', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      shell(
        Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                LegacyConnectionForm(
                  initialHost: '192.168.1.1',
                  busy: false,
                  onConnect: (_, __) async => true,
                ),
                LegacyConnectionForm(
                  initialHost: '192.168.1.2',
                  busy: false,
                  onConnect: (_, __) async => true,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final keys = tester
        .widgetList<Form>(find.byType(Form))
        .map((form) => form.key)
        .toList();
    expect(keys.length, 2);
    expect(keys.toSet().length, 2);
    final toggles = find.byKey(const ValueKey('legacy-key-visibility'));
    await tester.tap(toggles.first);
    await tester.pumpAndSettle();
    final inputs = tester
        .widgetList<EditableText>(field('legacy-key'))
        .toList();
    expect(inputs.first.obscureText, isFalse);
    expect(inputs.last.obscureText, isTrue);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'advanced form survives collapse, theme change and a second connection route',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = FakeFeatureAppRepository();
      final app = AppBloc(makeTestUseCases(repo));
      final theme = ValueNotifier(Brightness.light);
      final navigator = GlobalKey<NavigatorState>();
      addTearDown(repo.dispose);
      addTearDown(app.close);
      addTearDown(theme.dispose);
      await tester.pumpWidget(
        ValueListenableBuilder<Brightness>(
          valueListenable: theme,
          builder: (context, brightness, _) => shell(
            ConnectionScreen(app: app),
            brightness: brightness,
            navigatorKey: navigator,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await openAdvanced(tester);
      final firstKey = tester.widget<Form>(find.byType(Form)).key;
      await tester.enterText(field('legacy-host'), '192.168.1.77');
      await tester.enterText(field('legacy-key'), 'a' * 64);
      await tester.ensureVisible(
        find.byKey(const ValueKey('legacy-key-visibility')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('legacy-key-visibility')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<EditableText>(field('legacy-key')).obscureText,
        isFalse,
      );
      await tester.ensureVisible(find.text('خيارات متقدمة'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('خيارات متقدمة'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('خيارات متقدمة'));
      await tester.pumpAndSettle();
      expect(tester.widget<Form>(find.byType(Form)).key, firstKey);
      theme.value = Brightness.dark;
      await tester.pumpAndSettle();
      expect(tester.widget<Form>(find.byType(Form)).key, firstKey);
      expect(
        tester.widget<EditableText>(field('legacy-host')).controller.text,
        '192.168.1.77',
      );
      unawaited(
        navigator.currentState!.push<void>(
          MaterialPageRoute(builder: (_) => ConnectionScreen(app: app)),
        ),
      );
      await tester.pumpAndSettle();
      await openAdvanced(tester);
      final allKeys = tester
          .widgetList<Form>(find.byType(Form, skipOffstage: false))
          .map((form) => form.key)
          .toList();
      expect(allKeys.length, 2);
      expect(allKeys.toSet().length, 2);
      navigator.currentState!.pop();
      await tester.pumpAndSettle();
      expect(
        tester.widget<EditableText>(field('legacy-host')).controller.text,
        '192.168.1.77',
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('robot identity label is always فيمو even for a custom profile', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = FakeFeatureAppRepository(
      session: AppSession(
        loading: false,
        profile: const RobotProfile(name: 'حلا'),
      ),
    );
    final app = AppBloc(makeTestUseCases(repo));
    addTearDown(repo.dispose);
    addTearDown(app.close);
    await tester.pumpWidget(
      shell(
        Scaffold(
          body: RobotScreen(app: app, onConnect: () {}),
        ),
        brightness: Brightness.dark,
        textScale: 2,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('فيمو'), findsOneWidget);
    expect(find.text('حلا'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
