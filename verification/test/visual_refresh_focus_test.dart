import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:vimo/core/domain/entities/robot_models.dart';
import 'package:vimo/core/theme/app_theme.dart';
import 'package:vimo/features/cloud/domain/usecases/cloud_usecases.dart';
import 'package:vimo/features/connection/domain/usecases/connection_usecases.dart';
import 'package:vimo/features/focus/domain/repositories/focus_repository.dart';
import 'package:vimo/features/focus/domain/usecases/focus_usecases.dart';
import 'package:vimo/features/focus/presentation/screens/focus_screen.dart';
import 'package:vimo/features/home/domain/usecases/home_usecases.dart';
import 'package:vimo/features/home/domain/repositories/home_repository.dart';
import 'package:vimo/features/robot/domain/usecases/robot_usecases.dart';
import 'package:vimo/features/routines/domain/usecases/routines_usecases.dart';
import 'package:vimo/features/session/domain/entities/app_session.dart';
import 'package:vimo/features/session/domain/repositories/app_repository.dart';
import 'package:vimo/features/session/domain/usecases/app_usecases.dart';
import 'package:vimo/features/session/presentation/manager/app_bloc.dart';

class _Connection extends Mock implements ConnectionUseCases {}

class _Cloud extends Mock implements CloudUseCases {}

class _HomeRepository extends Mock implements HomeRepository {}

class _Robot extends Mock implements RobotUseCases {}

class _Routines extends Mock implements RoutinesUseCases {}

class _Sessions implements AppRepository {
  _Sessions(this.current);
  @override
  AppSession current;
  final _changes = StreamController<AppSession>.broadcast(sync: true);
  @override
  Stream<AppSession> get sessions => _changes.stream;
  void publish(AppSession value) {
    current = value;
    _changes.add(value);
  }

  @override
  Future<void> initialize() async {}
  @override
  void setForeground(bool value) {}
  @override
  void setProvisioning(bool value, {bool notify = true}) {}
  @override
  Future<void> dispose() => _changes.close();
}

class _FocusCommands implements FocusRepository {
  final starts = <({String title, int focus, int rest})>[];
  final controls = <String>[];
  @override
  Future<void> startFocus(
    String title,
    int focusMinutes,
    int breakMinutes,
  ) async {
    starts.add((title: title, focus: focusMinutes, rest: breakMinutes));
  }

  @override
  Future<void> controlFocus(String action) async => controls.add(action);
}

AppSession _session({
  String status = 'idle',
  bool connected = true,
  bool busy = false,
  int remaining = 1500,
}) => AppSession(
  loading: false,
  connected: connected,
  busy: busy,
  remainingSeconds: remaining,
  snapshot: RobotSnapshot(
    hardwareId: 'focus-widget-fixture',
    profile: const RobotProfile(),
    focus: FocusState(status: status, duration: 1500, remaining: remaining),
    routines: const [],
    receivedAt: DateTime.utc(2026, 11, 28),
  ),
);

AppBloc _bloc(_Sessions sessions, _FocusCommands focus) {
  final bloc = AppBloc(
    AppUseCases(
      sessions,
      connection: _Connection(),
      focus: FocusUseCases(focus),
      routines: _Routines(),
      robot: _Robot(),
      cloud: _Cloud(),
      home: HomeUseCases(_HomeRepository()),
    ),
  );
  addTearDown(() async {
    await bloc.close();
    await sessions.dispose();
  });
  return bloc;
}

Widget _host(
  Widget child, {
  Brightness brightness = Brightness.dark,
  double scale = 1,
}) => MaterialApp(
  locale: const Locale('ar'),
  supportedLocales: const [Locale('ar'), Locale('en')],
  localizationsDelegates: GlobalMaterialLocalizations.delegates,
  theme: vimoTheme(brightness),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(
      context,
    ).copyWith(disableAnimations: true, textScaler: TextScaler.linear(scale)),
    child: child!,
  ),
  home: Scaffold(body: child),
);

void _viewport(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Finder _field(String key) => find.descendant(
  of: find.byKey(ValueKey(key)),
  matching: find.byType(EditableText),
);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump(const Duration(milliseconds: 350));
  await tester.tap(finder);
  await tester.pump();
  // The async button intentionally keeps spinning while its confirmation
  // dialog awaits a decision. Bounded pumps allow that real interaction.
  await tester.pump(const Duration(seconds: 1));
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  testWidgets(
    'manual duration rejects invalid bounds and preserves start payloads including Arabic digits',
    (tester) async {
      _viewport(tester, const Size(440, 1400));
      final sessions = _Sessions(_session());
      final commands = _FocusCommands();
      final bloc = _bloc(sessions, commands);
      await tester.pumpWidget(_host(FocusScreen(app: bloc, onConnect: () {})));
      await tester.pumpAndSettle();
      await tester.enterText(_field('focus-title'), 'مراجعة الدرس');

      for (final invalid in [
        (minutes: '0', rest: '5'),
        (minutes: '121', rest: '5'),
        (minutes: '25', rest: '61'),
      ]) {
        await tester.enterText(_field('focus-minutes'), invalid.minutes);
        await tester.enterText(_field('focus-break'), invalid.rest);
        await _tap(tester, find.text('ابدأ التركيز'));
        expect(commands.starts, isEmpty);
      }
      for (final valid in [
        (minutes: '1', rest: '0', expectedMinutes: 1, expectedRest: 0),
        (minutes: '120', rest: '60', expectedMinutes: 120, expectedRest: 60),
        (minutes: '٤٥', rest: '٥', expectedMinutes: 45, expectedRest: 5),
      ]) {
        await tester.enterText(_field('focus-minutes'), valid.minutes);
        await tester.enterText(_field('focus-break'), valid.rest);
        await _tap(tester, find.text('ابدأ التركيز'));
        expect(commands.starts.last, (
          title: 'مراجعة الدرس',
          focus: valid.expectedMinutes,
          rest: valid.expectedRest,
        ));
      }
      expect(commands.starts, hasLength(3));
      expect(find.byType(TimePickerDialog), findsNothing);
      expect(find.byType(EditableText), findsNWidgets(3));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'pause resume and confirmed finish reach the original command values',
    (tester) async {
      _viewport(tester, const Size(440, 1100));
      final sessions = _Sessions(_session(status: 'running'));
      final commands = _FocusCommands();
      final bloc = _bloc(sessions, commands);
      await tester.pumpWidget(_host(FocusScreen(app: bloc, onConnect: () {})));
      await tester.pumpAndSettle();
      await _tap(tester, find.text('إيقاف مؤقت'));
      expect(commands.controls, ['pause']);

      sessions.publish(_session(status: 'paused'));
      await tester.pumpAndSettle();
      await _tap(tester, find.text('متابعة الجلسة'));
      expect(commands.controls, ['pause', 'resume']);

      await _tap(tester, find.text('إنهاء الجلسة'));
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(commands.controls, ['pause', 'resume']);
      await _tap(tester, find.text('متابعة التركيز'));
      expect(commands.controls, ['pause', 'resume']);
      await _tap(tester, find.text('إنهاء الجلسة'));
      await _tap(tester, find.widgetWithText(FilledButton, 'إنهاء الجلسة'));
      expect(commands.controls, ['pause', 'resume', 'cancel']);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'offline focus keeps reconnect accessible and does not claim a completed zero countdown',
    (tester) async {
      _viewport(tester, const Size(440, 1200));
      final sessions = _Sessions(
        _session(status: 'running', connected: false, remaining: 0),
      );
      final commands = _FocusCommands();
      final bloc = _bloc(sessions, commands);
      var connections = 0;
      await tester.pumpWidget(
        _host(FocusScreen(app: bloc, onConnect: () => connections++)),
      );
      await tester.pumpAndSettle();
      expect(find.text('00:00'), findsOneWidget);
      expect(find.text('جلسة مكتملة'), findsNothing);
      await _tap(tester, find.text('إيقاف مؤقت'));
      await _tap(tester, find.text('إنهاء الجلسة'));
      expect(commands.controls, isEmpty);
      expect(find.byType(AlertDialog), findsNothing);
      await _tap(tester, find.text('إعادة الاتصال بفيمو'));
      expect(connections, 1);
      sessions.publish(_session(connected: false));
      await tester.pumpAndSettle();
      await _tap(tester, find.text('اربط فيمو للبدء'));
      expect(connections, 2);
      expect(commands.starts, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'waiting for clock prevents pause while retaining explicit finish',
    (tester) async {
      _viewport(tester, const Size(440, 1100));
      final sessions = _Sessions(_session(status: 'waiting_clock'));
      final commands = _FocusCommands();
      final bloc = _bloc(sessions, commands);
      await tester.pumpWidget(_host(FocusScreen(app: bloc, onConnect: () {})));
      await tester.pumpAndSettle();
      expect(find.text('بانتظار ضبط ساعة الروبوت'), findsOneWidget);
      await _tap(tester, find.text('إيقاف مؤقت'));
      expect(commands.controls, isEmpty);
      await _tap(tester, find.text('إنهاء الجلسة'));
      await _tap(tester, find.widgetWithText(FilledButton, 'إنهاء الجلسة'));
      expect(commands.controls, ['cancel']);
      expect(tester.takeException(), isNull);
    },
  );

  for (final brightness in Brightness.values) {
    testWidgets(
      '320px and 2x text ${brightness.name}: timer, manual form and active controls stay usable',
      (tester) async {
        _viewport(tester, const Size(320, 1000));
        final sessions = _Sessions(_session());
        final commands = _FocusCommands();
        final bloc = _bloc(sessions, commands);
        await tester.pumpWidget(
          _host(
            FocusScreen(app: bloc, onConnect: () {}),
            brightness: brightness,
            scale: 2,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(_field('focus-minutes'));
        await tester.enterText(_field('focus-minutes'), '30');
        await tester.enterText(_field('focus-break'), '5');
        await _tap(tester, find.text('ابدأ التركيز'));
        expect(commands.starts.single.focus, 30);
        expect(find.byType(TimePickerDialog), findsNothing);
        expect(tester.takeException(), isNull);
        sessions.publish(_session(status: 'paused'));
        await tester.pumpAndSettle();
        await _tap(tester, find.text('متابعة الجلسة'));
        expect(commands.controls, ['resume']);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
