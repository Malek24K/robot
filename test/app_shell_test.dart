import 'support/feature_harness.dart';
import 'package:vimo/features/appearance/domain/usecases/appearance_usecases.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vimo/bootstrap.dart';
import 'package:vimo/features/session/domain/repositories/app_repository.dart';
import 'package:vimo/features/session/presentation/manager/app_bloc.dart';
import 'package:vimo/features/session/presentation/manager/navigation_cubit.dart';
import 'package:vimo/features/session/presentation/screens/vimo_app.dart';
import 'package:vimo/features/appearance/presentation/manager/appearance_cubit.dart';
import 'package:vimo/features/home/presentation/widgets/achievement_panel.dart';
import 'package:vimo/features/home/presentation/widgets/home_hero_card.dart';
import 'support/test_app_repository.dart';

Widget appHarness(
  AppBloc app,
  AppearanceCubit appearance,
  NavigationCubit navigation,
) => RepositoryProvider<AppRepository>.value(
  value: app.useCases.repository,
  child: MultiBlocProvider(
    providers: [
      BlocProvider<AppBloc>.value(value: app),
      BlocProvider<AppearanceCubit>.value(value: appearance),
      BlocProvider<NavigationCubit>.value(value: navigation),
    ],
    child: const VimoApp(),
  ),
);

void main() {
  test('Production composition root is constructible', () {
    expect(const VimoBootstrap(), isA<StatefulWidget>());
  });

  testWidgets(
    'A focus tick does not rebuild shell, hero or achievement panel',
    (tester) async {
      tester.view.physicalSize = const Size(412, 1100);
      tester.view.devicePixelRatio = 1;
      tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
          FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(
        tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final repository = TestAppRepository(
        exampleSession(active: true, remaining: 1500),
      );
      final bloc = AppBloc(makeTestUseCases(repository));
      final appearance = AppearanceCubit(AppearanceUseCases(TestPreferences()));
      final navigation = NavigationCubit();
      addTearDown(() async {
        await bloc.close();
        await appearance.close();
        await navigation.close();
        await repository.dispose();
      });
      await appearance.load();
      await tester.pumpWidget(appHarness(bloc, appearance, navigation));
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
      var shell = 0, hero = 0, achievement = 0;
      final previous = debugOnRebuildDirtyWidget;
      debugOnRebuildDirtyWidget = (element, builtOnce) {
        if (element.widget is VimoShell) shell++;
        if (element.widget is HomeHeroCard) hero++;
        if (element.widget is AchievementPanel) achievement++;
      };
      addTearDown(() => debugOnRebuildDirtyWidget = previous);
      repository.publish(exampleSession(active: true, remaining: 1499));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));
      expect(bloc.remainingSeconds, 1499);
      expect(shell, 0);
      expect(hero, 0);
      expect(achievement, 0);
      expect(tester.takeException(), isNull);
      debugOnRebuildDirtyWidget = previous;
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'RTL navigation, theme changes and adaptive layout retain focus draft',
    (tester) async {
      tester.view.physicalSize = const Size(412, 1100);
      tester.view.devicePixelRatio = 1;
      tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
          FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(
        tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final repository = TestAppRepository();
      final bloc = AppBloc(makeTestUseCases(repository));
      final appearance = AppearanceCubit(AppearanceUseCases(TestPreferences()));
      final navigation = NavigationCubit();
      addTearDown(() async {
        await bloc.close();
        await appearance.close();
        await navigation.close();
        await repository.dispose();
      });
      await appearance.load();
      await tester.pumpWidget(appHarness(bloc, appearance, navigation));
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('التركيز').last);
      await tester.pump(const Duration(milliseconds: 500));
      final title = find.byKey(const ValueKey('focus-title'));
      await tester.ensureVisible(title);
      await tester.enterText(title, 'مسودة لا تضيع');
      FocusManager.instance.primaryFocus?.unfocus();
      await appearance.select(ThemePreference.dark);
      tester.view.physicalSize = const Size(1000, 1100);
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(NavigationRail), findsOneWidget);
      expect(find.text('مسودة لا تضيع'), findsOneWidget);
      navigation.select(2);
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.textContaining('PM'), findsWidgets);
      navigation.select(1);
      tester.view.physicalSize = const Size(412, 1100);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('مسودة لا تضيع'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
