// Test-only data and no-network repository. Never imported by production lib/.
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:vimo/core/domain/entities/robot_models.dart';
import 'package:vimo/features/session/domain/entities/app_session.dart';
import 'package:vimo/features/session/domain/repositories/app_repository.dart';
import 'package:vimo/features/session/domain/usecases/app_usecases.dart';
import 'package:vimo/features/session/presentation/manager/app_bloc.dart';
import 'package:vimo/features/session/presentation/manager/navigation_cubit.dart';
import 'package:vimo/features/session/presentation/screens/vimo_app.dart';
import 'package:vimo/features/appearance/domain/entities/theme_preference.dart';
import 'package:vimo/features/appearance/domain/repositories/preferences_repository.dart';
import 'package:vimo/features/appearance/domain/usecases/appearance_usecases.dart';
import 'package:vimo/features/appearance/presentation/manager/appearance_cubit.dart';
import 'package:vimo/features/connection/domain/repositories/connection_repository.dart';
import 'package:vimo/features/connection/domain/usecases/connection_usecases.dart';
import 'package:vimo/features/focus/domain/repositories/focus_repository.dart';
import 'package:vimo/features/focus/domain/usecases/focus_usecases.dart';
import 'package:vimo/features/routines/domain/repositories/routines_repository.dart';
import 'package:vimo/features/routines/domain/usecases/routines_usecases.dart';
import 'package:vimo/features/robot/domain/repositories/robot_repository.dart';
import 'package:vimo/features/robot/domain/usecases/robot_usecases.dart';
import 'package:vimo/features/cloud/domain/repositories/cloud_repository.dart';
import 'package:vimo/features/cloud/domain/usecases/cloud_usecases.dart';
import 'package:vimo/features/home/data/repositories/home_repository_impl.dart';
import 'package:vimo/features/home/domain/usecases/home_usecases.dart';

AppSession visualSession({
  bool connected = true,
  bool active = false,
  int remaining = 0,
}) {
  const profile = RobotProfile(name: 'فيمو', personality: 'playful');
  const routines = [
    Routine(
      id: 'sample-morning',
      title: 'بداية يوم هادئة',
      minute: 510,
      days: 127,
      action: 'wake',
    ),
    Routine(
      id: 'sample-break',
      title: 'وقت استراحة قصيرة',
      minute: 780,
      days: 31,
      action: 'break',
    ),
    Routine(
      id: 'sample-night',
      title: 'لحظة هدوء',
      minute: 1320,
      days: 127,
      action: 'sleep',
      enabled: false,
    ),
  ];
  return AppSession(
    loading: false,
    connected: connected,
    robotConfigured: true,
    profile: profile,
    routines: routines,
    remainingSeconds: remaining,
    snapshot: RobotSnapshot(
      hardwareId: 'SAMPLE-UI-ONLY',
      profile: profile,
      routines: routines,
      receivedAt: DateTime(2026, 11, 28),
      clockReady: true,
      displayReady: true,
      faceAnimationCount: 15,
      focus: FocusState(
        id: active ? 'sample-focus' : '',
        title: active ? 'مراجعة الفصل الأول' : '',
        status: active ? 'running' : 'idle',
        remaining: remaining,
        completedTotal: 12,
        focusMinutesTotal: 300,
      ),
    ),
  );
}

class VisualRepository
    implements
        AppRepository,
        ConnectionRepository,
        FocusRepository,
        RoutinesRepository,
        RobotRepository,
        CloudRepository {
  VisualRepository([AppSession? session]) : value = session ?? visualSession();
  AppSession value;
  final changes = StreamController<AppSession>.broadcast(sync: true);
  final commands = <String>[];
  @override
  AppSession get current => value;
  @override
  Stream<AppSession> get sessions => changes.stream;
  @override
  List<Routine> get currentRoutines => value.routines;
  void publish(AppSession session) {
    value = session;
    changes.add(session);
  }

  @override
  Future<void> initialize() async {}
  @override
  void setForeground(bool value) {}
  @override
  void setProvisioning(bool value, {bool notify = true}) {}
  @override
  Future<void> dispose() => changes.close();
  @override
  Future<void> showExpression(String id) async {
    commands.add('expression:$id');
  }

  @override
  Future<void> sendLocalMessage(String text) async {
    commands.add('message:$text');
  }

  @override
  Future<void> startFocus(String title, int minutes, int pause) async {
    commands.add('start:$title:$minutes:$pause');
  }

  @override
  Future<void> controlFocus(String action) async {
    commands.add('focus:$action');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw StateError(
    'Unexpected UI command in test: ${invocation.memberName}',
  );
}

class VisualPreferences implements PreferencesRepository {
  VisualPreferences(this.value);
  ThemePreference value;
  @override
  Future<ThemePreference> readTheme() async => value;
  @override
  Future<void> saveTheme(ThemePreference value) async {
    this.value = value;
  }
}

class VisualFixture {
  VisualFixture({
    ThemePreference theme = ThemePreference.dark,
    AppSession? session,
  }) : repository = VisualRepository(session),
       preferences = VisualPreferences(theme) {
    app = AppBloc(
      AppUseCases(
        repository,
        connection: ConnectionUseCases(repository),
        focus: FocusUseCases(repository),
        routines: RoutinesUseCases(repository),
        robot: RobotUseCases(repository),
        cloud: CloudUseCases(repository),
        home: HomeUseCases(HomeRepositoryImpl(repository)),
      ),
    );
    appearance = AppearanceCubit(AppearanceUseCases(preferences));
  }
  final VisualRepository repository;
  final VisualPreferences preferences;
  late final AppBloc app;
  late final AppearanceCubit appearance;
  final navigation = NavigationCubit();
  Future<void> initialize() => appearance.load();
  Widget build() => MultiBlocProvider(
    providers: [
      BlocProvider<AppBloc>.value(value: app),
      BlocProvider<AppearanceCubit>.value(value: appearance),
      BlocProvider<NavigationCubit>.value(value: navigation),
    ],
    child: const VimoApp(),
  );
  Future<void> dispose() async {
    await app.close();
    await appearance.close();
    await navigation.close();
    await repository.dispose();
  }
}
