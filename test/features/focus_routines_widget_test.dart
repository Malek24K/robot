import '../support/feature_harness.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vimo/features/session/domain/entities/app_session.dart';
import 'package:vimo/core/domain/entities/robot_models.dart';
import 'package:vimo/features/session/presentation/manager/app_bloc.dart';
import 'package:vimo/features/focus/presentation/screens/focus_screen.dart';
import 'package:vimo/features/focus/presentation/widgets/focus_ring_painter.dart';
import 'package:vimo/features/routines/presentation/screens/routines_screen.dart';
import 'package:vimo/core/theme/app_theme.dart';

class FeatureRepository implements AllTestRepositories {
  FeatureRepository({AppSession? initial})
    : _value = initial ?? AppSession(loading: false, connected: true);
  AppSession _value;
  final changes = StreamController<AppSession>.broadcast(sync: true);
  Routine? saved;
  int starts = 0;
  int? focusMinutes, breakMinutes;
  @override
  AppSession get current => _value;
  @override
  Stream<AppSession> get sessions => changes.stream;
  @override
  List<Routine> get currentRoutines => current.routines;
  @override
  Future<void> startFocus(
    String title,
    int focusMinutes,
    int breakMinutes,
  ) async {
    starts++;
    this.focusMinutes = focusMinutes;
    this.breakMinutes = breakMinutes;
  }

  @override
  Future<void> saveRoutine(Routine routine) async {
    saved = routine;
    _value = AppSession(
      loading: false,
      connected: true,
      routines: [routine],
      routinesDirty: true,
    );
    changes.add(_value);
  }

  @override
  Future<void> dispose() => changes.close();
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget appFor(
  Widget child, {
  Brightness brightness = Brightness.light,
  double scale = 1,
}) => MaterialApp(
  theme: vimoTheme(brightness),
  locale: const Locale('ar'),
  supportedLocales: const [Locale('ar'), Locale('en')],
  localizationsDelegates: GlobalMaterialLocalizations.delegates,
  builder: (context, widget) => MediaQuery(
    data: MediaQuery.of(
      context,
    ).copyWith(disableAnimations: true, textScaler: TextScaler.linear(scale)),
    child: widget!,
  ),
  home: Scaffold(body: child),
);
Finder field(String key) => find.descendant(
  of: find.byKey(ValueKey(key)),
  matching: find.byType(EditableText),
);
void viewport(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

AppBloc blocFor(FeatureRepository repository) {
  final bloc = AppBloc(makeTestUseCases(repository));
  addTearDown(() async {
    await bloc.close();
    await repository.dispose();
  });
  return bloc;
}

void main() {
  testWidgets(
    'focus numeric draft Cubit reaches real AppBloc command only after valid input',
    (tester) async {
      viewport(tester, const Size(500, 1300));
      final repository = FeatureRepository();
      final bloc = blocFor(repository);
      await tester.pumpWidget(appFor(FocusScreen(app: bloc, onConnect: () {})));
      await tester.pumpAndSettle();
      await tester.enterText(field('focus-minutes'), '121');
      await tester.ensureVisible(find.text('ابدأ التركيز'));
      await tester.tap(find.text('ابدأ التركيز'));
      await tester.pumpAndSettle();
      expect(repository.starts, 0);
      await tester.enterText(field('focus-minutes'), '٤٥');
      await tester.enterText(field('focus-break'), '٠');
      await tester.ensureVisible(find.text('ابدأ التركيز'));
      await tester.tap(find.text('ابدأ التركيز'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
      expect(repository.starts, 1);
      expect(repository.focusMinutes, 45);
      expect(repository.breakMinutes, 0);
      expect(find.byType(TimePickerDialog), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('routine UI rejects 13 and submits 11:59 PM as protocol 1439', (
    tester,
  ) async {
    viewport(tester, const Size(500, 1600));
    final repository = FeatureRepository();
    final bloc = blocFor(repository);
    await tester.pumpWidget(appFor(RoutinesScreen(app: bloc)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إضافة روتين'));
    await tester.pumpAndSettle();
    await tester.enterText(field('routine-title'), 'وقت الماء');
    await tester.enterText(field('routine-hour'), '13');
    await tester.ensureVisible(find.text('حفظ الروتين'));
    await tester.tap(find.text('حفظ الروتين'));
    await tester.pumpAndSettle();
    expect(repository.saved, isNull);
    await tester.enterText(field('routine-hour'), '١١');
    await tester.enterText(field('routine-minute'), '٥٩');
    await tester.ensureVisible(find.byKey(const ValueKey('routine-pm')));
    await tester.tap(find.byKey(const ValueKey('routine-pm')));
    await tester.ensureVisible(find.text('حفظ الروتين'));
    await tester.tap(find.text('حفظ الروتين'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    expect(repository.saved!.minute, 1439);
    expect(repository.saved!.days, 127);
    expect(find.byType(RoutineEditor), findsNothing);
    expect(find.byType(TimePickerDialog), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'offline zero countdown stays unconfirmed and ring reads Bloc snapshot',
    (tester) async {
      final repository = FeatureRepository(
        initial: AppSession(
          loading: false,
          connected: false,
          remainingSeconds: 0,
          snapshot: RobotSnapshot(
            hardwareId: 'test',
            profile: const RobotProfile(),
            focus: const FocusState(
              status: 'running',
              remaining: 1,
              duration: 60,
            ),
            routines: const [],
            receivedAt: DateTime.now(),
          ),
        ),
      );
      final bloc = blocFor(repository);
      await tester.pumpWidget(appFor(FocusScreen(app: bloc, onConnect: () {})));
      await tester.pumpAndSettle();
      expect(find.text('00:00'), findsOneWidget);
      expect(find.text('جلسة مكتملة'), findsNothing);
      final ring = tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .map((widget) => widget.painter)
          .whereType<FocusRingPainter>()
          .single;
      expect(ring.progress, 0);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    '320px dark 2x editor exposes AM/PM and preserves disabled routine identity',
    (tester) async {
      viewport(tester, const Size(320, 1000));
      const routine = Routine(
        id: 'preserve',
        title: 'وقت الماء',
        minute: 0,
        days: 5,
        action: 'water',
        enabled: false,
      );
      final repository = FeatureRepository(
        initial: AppSession(
          loading: false,
          connected: true,
          routines: [routine],
        ),
      );
      final bloc = blocFor(repository);
      await tester.pumpWidget(
        appFor(
          FocusScreen(app: bloc, onConnect: () {}),
          brightness: Brightness.dark,
          scale: 2,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(
        appFor(
          RoutinesScreen(app: bloc),
          brightness: Brightness.dark,
          scale: 2,
        ),
      );
      await tester.pumpAndSettle();
      final edit = find.byKey(const ValueKey('routine-edit-preserve'));
      await tester.scrollUntilVisible(
        edit,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(edit);
      await tester.pumpAndSettle();
      await tester.tap(edit);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        tester.widget<EditableText>(field('routine-hour')).controller.text,
        '12',
      );
      await tester.ensureVisible(find.byKey(const ValueKey('routine-pm')));
      await tester.tap(find.byKey(const ValueKey('routine-pm')));
      await tester.enterText(field('routine-minute'), '30');
      await tester.ensureVisible(find.text('حفظ الروتين'));
      await tester.tap(find.text('حفظ الروتين'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
      expect(repository.saved!.id, routine.id);
      expect(repository.saved!.enabled, false);
      expect(repository.saved!.days, 5);
      expect(repository.saved!.action, 'water');
      expect(repository.saved!.minute, 750);
      expect(tester.takeException(), isNull);
    },
  );
}
