import 'feature_harness.dart';
import 'dart:async';
import 'package:vimo/features/session/domain/entities/app_session.dart';
import 'package:vimo/core/domain/entities/robot_models.dart';
import 'package:vimo/features/appearance/domain/entities/theme_preference.dart';
import 'package:vimo/features/appearance/domain/repositories/preferences_repository.dart';

/// Test/preview fixture only. Production bootstrap never imports this file.
AppSession exampleSession({int remaining = 0, bool active = false}) {
  const profile = RobotProfile(name: 'حلا', personality: 'playful');
  const routines = [
    Routine(
      id: 'preview-morning',
      title: 'بداية يوم هادئة',
      minute: 510,
      days: 127,
      action: 'wake',
    ),
    Routine(
      id: 'preview-break',
      title: 'وقت استراحة قصيرة',
      minute: 780,
      days: 31,
      action: 'break',
    ),
  ];
  return AppSession(
    loading: false,
    connected: true,
    robotConfigured: true,
    profile: profile,
    routines: routines,
    routinesDirty: true,
    remainingSeconds: remaining,
    snapshot: RobotSnapshot(
      hardwareId: 'PREVIEW',
      profile: profile,
      routines: routines,
      receivedAt: DateTime.now(),
      clockReady: true,
      displayReady: true,
      faceAnimationCount: 15,
      focus: FocusState(
        id: active ? 'test-focus' : '',
        title: active ? 'مراجعة الفصل الأول' : '',
        status: active ? 'running' : 'idle',
        remaining: remaining,
        completedTotal: 12,
        focusMinutesTotal: 300,
      ),
    ),
  );
}

class TestAppRepository implements AllTestRepositories {
  TestAppRepository([AppSession? initial])
    : _current = initial ?? exampleSession();
  AppSession _current;
  final _changes = StreamController<AppSession>.broadcast(sync: true);
  @override
  AppSession get current => _current;
  @override
  Stream<AppSession> get sessions => _changes.stream;
  @override
  List<Routine> get currentRoutines => current.routines;
  void publish(AppSession session) {
    _current = session;
    _changes.add(session);
  }

  @override
  Future<void> initialize() async {}
  @override
  void setForeground(bool value) {}
  @override
  void setProvisioning(bool value, {bool notify = true}) {}
  @override
  Future<void> dispose() => _changes.close();
  @override
  dynamic noSuchMethod(Invocation invocation) => throw StateError(
    'Preview/test did not authorize command: ' +
        invocation.memberName.toString(),
  );
}

class TestPreferences implements PreferencesRepository {
  TestPreferences([this.value = ThemePreference.light]);
  ThemePreference value;
  @override
  Future<ThemePreference> readTheme() async => value;
  @override
  Future<void> saveTheme(ThemePreference preference) async =>
      value = preference;
}
