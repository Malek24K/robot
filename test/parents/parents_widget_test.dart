import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vimo/core/theme/app_theme.dart';
import 'package:vimo/features/parents/domain/entities/parents_models.dart';
import 'package:vimo/features/parents/domain/usecases/parents_usecases.dart';
import 'package:vimo/features/parents/presentation/manager/parents_cubit.dart';
import 'package:vimo/features/parents/presentation/screens/parents_screen.dart';
import 'package:vimo/features/parents/presentation/widgets/parents_pin_sheet.dart';

import 'parents_test_support.dart';

Finder _key(String key) => find.byKey(ValueKey(key));
Finder _field(String key) =>
    find.descendant(of: _key(key), matching: find.byType(EditableText));

Future<void> _tap(WidgetTester tester, String key) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pump();
  if (_key(key).evaluate().isEmpty) {
    final scrollable = find
        .descendant(
          of: find.byType(ListView).first,
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      _key(key),
      500,
      scrollable: scrollable,
      maxScrolls: 80,
    );
  }
  await Scrollable.ensureVisible(tester.element(_key(key)), alignment: 0.5);
  await tester.pump(const Duration(milliseconds: 350));
  await tester.tap(_key(key));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 350));
}

void _viewport(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<ParentsCubit> _mount(
  WidgetTester tester,
  FakeParentsRepository repository, {
  bool ready = false,
  Brightness brightness = Brightness.light,
  double scale = 1,
}) async {
  final cubit = ParentsCubit(ParentsUseCases(repository));
  addTearDown(() async {
    if (!cubit.isClosed) await cubit.close();
  });
  await cubit.load();
  if (ready) await cubit.login('012345');
  await tester.pumpWidget(
    MaterialApp(
      key: ValueKey(cubit),
      theme: vimoTheme(brightness),
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: true,
          textScaler: TextScaler.linear(scale),
        ),
        child: child!,
      ),
      home: BlocProvider.value(value: cubit, child: const ParentsScreen()),
    ),
  );
  await tester.pumpAndSettle();
  return cubit;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    WidgetController.hitTestWarningShouldBeFatal = true;
    addTearDown(() => WidgetController.hitTestWarningShouldBeFatal = false);
  });
  setUpAll(() async {
    for (final entry in {
      'VimoArabic': [
        'assets/fonts/NotoSansArabic-Regular.ttf',
        'assets/fonts/NotoSansArabic-Bold.ttf',
      ],
      'VimoLatin': [
        'assets/fonts/NotoSans-Regular.ttf',
        'assets/fonts/NotoSans-Bold.ttf',
      ],
    }.entries) {
      final loader = FontLoader(entry.key);
      for (final path in entry.value) {
        loader.addFont(rootBundle.load(path));
      }
      await loader.load();
    }
  });

  testWidgets(
    'unsupported firmware has clear update state and a working retry',
    (tester) async {
      _viewport(tester, const Size(412, 1000));
      final repository = FakeParentsRepository()
        ..handlers['status'] = () =>
            throw const ParentsFailure('unsupported', 'Firmware needs KIDS');
      final cubit = await _mount(tester, repository);
      expect(_key('parents-unsupported'), findsOneWidget);
      expect(find.byType(EditableText), findsNothing);
      repository.handlers.remove('status');
      await _tap(tester, 'parents-retry');
      expect(cubit.state.phase, ParentsPhase.login);
      expect(_field('parents-pin'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'PIN is obscured, short PIN rejected, valid submission clears field and waits',
    (tester) async {
      _viewport(tester, const Size(412, 1000));
      final repository = FakeParentsRepository();
      final cubit = await _mount(tester, repository);
      expect(
        tester.widget<EditableText>(_field('parents-pin')).obscureText,
        isTrue,
      );
      await tester.enterText(_field('parents-pin'), '12345');
      await _tap(tester, 'parents-login');
      expect(repository.calls.where((call) => call == 'login'), isEmpty);
      final pending = Completer<ParentsSnapshot>();
      repository.handlers['login'] = () => pending.future;
      await tester.enterText(_field('parents-pin'), '٠١٢٣٤٥');
      await _tap(tester, 'parents-login');
      expect(repository.loginPin, '012345');
      expect(
        tester.widget<EditableText>(_field('parents-pin')).controller.text,
        isEmpty,
      );
      expect(cubit.state.busy, isTrue);
      expect(cubit.state.phase, ParentsPhase.login);
      expect(cubit.state.snapshot, isNull);
      pending.complete(parentsSnapshot);
      await tester.pumpAndSettle();
      expect(cubit.state.phase, ParentsPhase.ready);
      expect(_field('parents-pin'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'wrong PIN shows error without retaining digits and allows retry',
    (tester) async {
      _viewport(tester, const Size(412, 1000));
      final repository = FakeParentsRepository()
        ..handlers['login'] = () =>
            throw const ParentsFailure('incorrect_pin', 'رمز الأهل غير صحيح.');
      await _mount(tester, repository);
      await tester.enterText(_field('parents-pin'), '012345');
      await _tap(tester, 'parents-login');
      expect(_key('parents-error'), findsOneWidget);
      expect(find.text('رمز الأهل غير صحيح.'), findsOneWidget);
      expect(
        tester.widget<EditableText>(_field('parents-pin')).controller.text,
        isEmpty,
      );
      repository.handlers.remove('login');
      await tester.enterText(_field('parents-pin'), '012345');
      await _tap(tester, 'parents-login');
      expect(_key('parents-error'), findsNothing);
      expect(_field('parents-name'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'physical enrollment shows ordered instructions before revealing the form',
    (tester) async {
      _viewport(tester, const Size(412, 1100));
      final repository = FakeParentsRepository()
        ..handlers['status'] = () => const ParentsStatus(
          configured: false,
          active: false,
          parentWindow: false,
          lockedReason: 'none',
        );
      final cubit = await _mount(tester, repository);
      expect(_key('parents-check-window'), findsOneWidget);
      expect(_field('parents-setup-code'), findsNothing);
      expect(find.textContaining('3 ثوانٍ'), findsOneWidget);
      repository.handlers['status'] = () => const ParentsStatus(
        configured: false,
        active: false,
        parentWindow: true,
        lockedReason: 'none',
      );
      await _tap(tester, 'parents-check-window');
      await tester.enterText(_field('parents-name'), 'ليان');
      await tester.enterText(_field('parents-age'), '٧');
      await tester.enterText(_field('parents-setup-code'), '123456');
      await tester.enterText(_field('parents-new-pin'), '012345');
      await tester.enterText(_field('parents-confirm-pin'), '012345');
      await _tap(tester, 'parents-enroll');
      expect(
        repository.enrolledProfile,
        const ChildProfile(name: 'ليان', age: 7),
      );
      expect(repository.enrollmentCode, '123456');
      expect(repository.enrollmentPin, '012345');
      expect(cubit.state.phase, ParentsPhase.ready);
      expect(_field('parents-setup-code'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'manual settings save converts AM/PM correctly and rejects out of range budget',
    (tester) async {
      _viewport(tester, const Size(412, 1100));
      final repository = FakeParentsRepository();
      await _mount(tester, repository, ready: true);
      await tester.enterText(_field('parents-daily-minutes'), '1441');
      await _tap(tester, 'parents-save');
      expect(repository.savedSettings, isNull);
      expect(find.text('أدخل قيمة من 15 إلى 1440'), findsOneWidget);
      await tester.enterText(_field('parents-daily-minutes'), '٦٠');
      await tester.enterText(_field('parents-bedtime-start-hour'), '١٢');
      await tester.enterText(_field('parents-bedtime-start-minute'), '٠٠');
      await _tap(tester, 'parents-bedtime-start-am');
      await tester.enterText(_field('parents-bedtime-end-hour'), '١٢');
      await tester.enterText(_field('parents-bedtime-end-minute'), '٠٠');
      await _tap(tester, 'parents-bedtime-end-pm');
      expect(find.byType(TimePickerDialog), findsNothing);
      await _tap(tester, 'parents-save');
      expect(repository.savedSettings?.dailyMinutes, 60);
      expect(repository.savedSettings?.bedtimeStart, 0);
      expect(repository.savedSettings?.bedtimeEnd, 12 * 60);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('session expiry closes PIN sheet and removes child settings', (
    tester,
  ) async {
    _viewport(tester, const Size(412, 1100));
    final repository = FakeParentsRepository();
    final cubit = await _mount(tester, repository, ready: true);
    expect(
      tester.widget<EditableText>(_field('parents-name')).controller.text,
      'ليان',
    );
    await _tap(tester, 'parents-change-pin');
    expect(find.byType(ParentsPinSheet), findsOneWidget);
    await tester.enterText(_field('parents-current-pin'), '012345');
    repository.events.add(ParentsAccessEvent.expired);
    await tester.pumpAndSettle();
    expect(find.byType(ParentsPinSheet), findsNothing);
    expect(_field('parents-name'), findsNothing);
    expect(_field('parents-current-pin'), findsNothing);
    expect(_field('parents-pin'), findsOneWidget);
    expect(cubit.state.snapshot, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('background locks and wipes PIN while inactive alone does not', (
    tester,
  ) async {
    _viewport(tester, const Size(412, 1000));
    final repository = FakeParentsRepository();
    final cubit = await _mount(tester, repository);
    await tester.enterText(_field('parents-pin'), '012345');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(
      tester.widget<EditableText>(_field('parents-pin')).controller.text,
      '012345',
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pumpAndSettle();
    expect(
      tester.widget<EditableText>(_field('parents-pin')).controller.text,
      isEmpty,
    );
    expect(repository.calls.where((call) => call == 'lock'), hasLength(1));
    expect(cubit.state.snapshot, isNull);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'refresh protects an unsaved child profile until discard is confirmed',
    (tester) async {
      _viewport(tester, const Size(412, 1100));
      final repository = FakeParentsRepository();
      await _mount(tester, repository, ready: true);
      await tester.enterText(_field('parents-name'), 'اسم جديد');
      await tester.tap(_key('parents-refresh'));
      await tester.pumpAndSettle();
      expect(find.text('لديك تعديلات غير محفوظة'), findsOneWidget);
      expect(repository.calls.where((call) => call == 'refresh'), isEmpty);
      await tester.tap(find.text('متابعة التعديل'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<EditableText>(_field('parents-name')).controller.text,
        'اسم جديد',
      );
      await tester.tap(_key('parents-refresh'));
      await tester.pumpAndSettle();
      await _tap(tester, 'parents-discard-draft');
      expect(repository.calls.where((call) => call == 'refresh'), hasLength(1));
      expect(
        tester.widget<EditableText>(_field('parents-name')).controller.text,
        'ليان',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('light and dark parent screens fit 320px at doubled text size', (
    tester,
  ) async {
    _viewport(tester, const Size(320, 1000));
    for (final brightness in [Brightness.light, Brightness.dark]) {
      for (final phase in ['login', 'enrollment', 'ready']) {
        final repository = FakeParentsRepository();
        if (phase == 'enrollment') {
          repository.handlers['status'] = () => const ParentsStatus(
            configured: false,
            active: false,
            parentWindow: true,
            lockedReason: 'none',
          );
        }
        await _mount(
          tester,
          repository,
          ready: phase == 'ready',
          brightness: brightness,
          scale: 2,
        );
        expect(tester.takeException(), isNull, reason: '$brightness / $phase');
        if (phase == 'ready') {
          await _tap(tester, 'parents-change-pin');
          expect(find.byType(ParentsPinSheet), findsOneWidget);
          expect(
            tester.takeException(),
            isNull,
            reason: '$brightness / PIN sheet',
          );
        }
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
      }
    }
  });
}
