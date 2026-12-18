import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:vimo/core/domain/entities/robot_models.dart';
import 'package:vimo/features/connection/data/datasources/robot_api.dart';
import 'package:vimo/core/utils.dart';
import 'package:vimo/features/cloud/data/datasources/cloud_api.dart';
import 'package:vimo/features/cloud/data/datasources/cloud_data_source.dart';
import 'package:vimo/features/cloud/data/models/cloud_session.dart';
import 'package:vimo/features/cloud/data/repositories/cloud_repository_impl.dart';
import 'package:vimo/features/connection/data/datasources/connection_data_source.dart';
import 'package:vimo/features/focus/data/repositories/focus_repository_impl.dart';
import 'package:vimo/features/focus/domain/usecases/focus_usecases.dart';
import 'package:vimo/features/home/data/repositories/home_repository_impl.dart';
import 'package:vimo/features/home/domain/entities/home_summary.dart';
import 'package:vimo/features/robot/data/repositories/robot_repository_impl.dart';
import 'package:vimo/features/robot/domain/usecases/robot_usecases.dart';
import 'package:vimo/features/routines/data/repositories/routines_repository_impl.dart';
import 'package:vimo/features/routines/domain/usecases/routines_usecases.dart';
import 'package:vimo/features/session/data/datasources/session_data_source.dart';
import 'package:vimo/features/session/data/repositories/app_repository_impl.dart';

import '../support/memory_storage.dart';

RobotSnapshot _snapshot({
  String id = '',
  int completed = 0,
  DateTime? receivedAt,
}) => RobotSnapshot(
  hardwareId: 'feature-test-robot',
  profile: const RobotProfile(),
  focus: FocusState(id: id, completedTotal: completed),
  routines: const [],
  receivedAt: receivedAt ?? DateTime.now(),
  clockReady: true,
);

class _Robot extends RobotApi {
  _Robot()
    : super(
        client: MockClient((_) async => throw StateError('No device access')),
      );
  final requestIds = <String>[];
  final titles = <String>[];
  bool failNextStart = false;
  String lastId = '';
  int clockSyncs = 0;
  @override
  bool get configured => true;
  @override
  Future<void> syncTime() async {
    clockSyncs++;
  }

  @override
  Future<void> startFocus({
    required String requestId,
    required String title,
    required int focusMinutes,
    required int breakMinutes,
  }) async {
    requestIds.add(requestId);
    titles.add(title);
    lastId = requestId;
    if (failNextStart) {
      failNextStart = false;
      throw const AppFailure('Simulated lost response after command send');
    }
  }

  @override
  Future<RobotSnapshot> state() async => _snapshot(id: lastId);
}

class _Cloud extends CloudApi {
  _Cloud(MemoryStorage storage)
    : super(
        storage,
        client: MockClient((_) async => throw StateError('No cloud access')),
      ) {
    url = 'https://synthetic.supabase.co';
    publicKey = 'synthetic-public-key';
  }
  Completer<Map<String, dynamic>>? pendingDashboard;
  bool failDashboard = false;
  bool buildConfigured = false;
  int loadCalls = 0;
  int dashboardCalls = 0;
  bool Function()? whileBusy;
  bool observedBusy = false;
  @override
  bool get preconfigured => buildConfigured;
  @override
  Future<void> load() async {
    loadCalls++;
  }

  void authenticate() {
    session = const CloudSession(
      accessToken: 'synthetic-access',
      refreshToken: 'synthetic-refresh',
      expiresAt: 4102444799,
      userId: 'synthetic-user',
      email: 'synthetic@example.invalid',
    );
  }

  @override
  Future<void> signIn(String email, String password) async {
    authenticate();
  }

  @override
  Future<void> signOut() async {
    session = null;
  }

  @override
  Future<Map<String, dynamic>> dashboard() async {
    dashboardCalls++;
    observedBusy = whileBusy?.call() ?? false;
    if (failDashboard) throw const AppFailure('Synthetic dashboard failure');
    if (pendingDashboard != null) return pendingDashboard!.future;
    return {
      'profile': {'friend_code': 'SYNTHETIC'},
      'friends': <Object>[],
    };
  }
}

void main() {
  test('focus retry keeps request identity until confirmation', () async {
    final robot = _Robot()..failNextStart = true;
    final source = SessionDataSource(storage: MemoryStorage(), robot: robot);
    addTearDown(source.dispose);
    source.applySnapshot(_snapshot());
    final focus = FocusUseCases(FocusRepositoryImpl(source));
    await expectLater(
      focus.startFocus('  دراسة  ', 25, 5),
      throwsA(isA<AppFailure>()),
    );
    expect(source.busy, isFalse);
    await focus.startFocus('دراسة', 25, 5);
    expect(robot.requestIds, hasLength(2));
    expect(robot.requestIds[1], robot.requestIds[0]);
    expect(robot.titles, ['دراسة', 'دراسة']);
    expect(robot.clockSyncs, 2);
    await focus.startFocus('دراسة', 25, 5);
    expect(robot.requestIds.last, isNot(robot.requestIds.first));
  });

  test(
    'background confirmation and changed draft each end retry identity',
    () async {
      final robot = _Robot()..failNextStart = true;
      final source = SessionDataSource(storage: MemoryStorage(), robot: robot);
      addTearDown(source.dispose);
      source.applySnapshot(_snapshot());
      final focus = FocusUseCases(FocusRepositoryImpl(source));
      await expectLater(
        focus.startFocus('', 25, 5),
        throwsA(isA<AppFailure>()),
      );
      final first = robot.requestIds.single;
      source.applySnapshot(_snapshot(id: first));
      await focus.startFocus('', 25, 5);
      expect(robot.requestIds.last, isNot(first));
      expect(robot.titles.last, 'جلسة تركيز');
      robot.failNextStart = true;
      await expectLater(
        focus.startFocus('A', 25, 5),
        throwsA(isA<AppFailure>()),
      );
      final uncertain = robot.requestIds.last;
      await focus.startFocus('B', 30, 5);
      expect(robot.requestIds.last, isNot(uncertain));
    },
  );

  for (final nextId in ['later-session', '']) {
    test(
      'focus confirmation survives a later ${nextId.isEmpty ? 'idle' : 'session'} snapshot',
      () async {
        final robot = _Robot()..failNextStart = true;
        final source = SessionDataSource(
          storage: MemoryStorage(),
          robot: robot,
        );
        addTearDown(source.dispose);
        source.applySnapshot(_snapshot());
        final focus = FocusUseCases(FocusRepositoryImpl(source));
        await expectLater(
          focus.startFocus('دراسة', 25, 5),
          throwsA(isA<AppFailure>()),
        );
        final confirmedId = robot.requestIds.single;
        // A background poll confirms the uncertain write. A subsequent robot
        // interaction changes the current ID before the same app draft starts.
        source.applySnapshot(_snapshot(id: confirmedId));
        source.applySnapshot(_snapshot(id: nextId));
        await focus.startFocus('دراسة', 25, 5);
        expect(robot.requestIds, hasLength(2));
        expect(robot.requestIds.last, isNot(confirmedId));
      },
    );
  }

  test('session cancels its feature listeners exactly once', () async {
    final source = SessionDataSource(storage: MemoryStorage(), robot: _Robot());
    addTearDown(source.dispose);
    var cancelled = 0;
    final events = StreamController<int>.broadcast(
      sync: true,
      onCancel: () => cancelled++,
    );
    addTearDown(events.close);
    final received = <int>[];
    source.ownSubscription(events.stream.listen(received.add));
    events.add(1);
    await source.dispose();
    events.add(2);
    await source.dispose();
    expect(received, [1]);
    expect(cancelled, 1);

    // Late registration cannot leave an observer attached to a closed session.
    source.ownSubscription(events.stream.listen(received.add));
    await Future<void>.delayed(Duration.zero);
    events.add(3);
    expect(received, [1]);
    expect(cancelled, 2);
  });

  test(
    'profile and routine draft edits preserve their shared atomic record',
    () async {
      final storage = MemoryStorage();
      final source = SessionDataSource(storage: storage, robot: _Robot());
      addTearDown(source.dispose);
      final profiles = RobotUseCases(RobotRepositoryImpl(source));
      final routines = RoutinesUseCases(RoutinesRepositoryImpl(source));
      await profiles.editProfile('رفيق', 'calm');
      const routine = Routine(
        id: 'routine-1',
        title: 'استراحة',
        minute: 735,
        days: 127,
        action: 'break',
      );
      await routines.saveRoutine(routine);
      var saved = await storage.readJson('local');
      expect(saved['profile'], {'name': 'رفيق', 'personality': 'calm'});
      expect(saved['profile_dirty'], isTrue);
      expect(saved['routines_dirty'], isTrue);
      expect((saved['routines'] as List).single['minute'], 735);
      await profiles.editProfile('فيمو', 'curious');
      saved = await storage.readJson('local');
      expect((saved['routines'] as List).single['id'], routine.id);
      await routines.removeRoutine(routine.id);
      saved = await storage.readJson('local');
      expect(saved['routines'], isEmpty);
      expect(saved['profile'], {'name': 'فيمو', 'personality': 'curious'});
    },
  );

  test(
    'cloud sign-in refreshes dashboard inside its exclusive transaction',
    () async {
      final storage = MemoryStorage();
      final source = SessionDataSource(storage: storage, robot: _Robot());
      final api = _Cloud(storage)..whileBusy = () => source.busy;
      final data = CloudDataSource(source, api: api);
      addTearDown(() async {
        await data.dispose();
        await source.dispose();
      });
      final repository = CloudRepositoryImpl(source, data);
      await repository.signIn(
        'synthetic@example.invalid',
        'synthetic-password',
      );
      expect(api.dashboardCalls, 1);
      expect(api.observedBusy, isTrue);
      expect(source.current.cloudSignedIn, isTrue);
      expect(source.current.friendCode, 'SYNTHETIC');
      expect(source.busy, isFalse);
    },
  );

  test(
    'cloud build metadata exists before init and survives an earlier storage failure',
    () async {
      final storage = MemoryStorage()..values['local'] = 'invalid local JSON';
      final source = SessionDataSource(storage: storage, robot: _Robot());
      final api = _Cloud(storage)..buildConfigured = true;
      final emitted = <bool>[];
      final subscription = source.sessions.listen(
        (state) => emitted.add(state.cloudPreconfigured),
      );
      final data = CloudDataSource(source, api: api);
      source.attach(connection: ConnectionDataSource(source), cloud: data);
      addTearDown(() async {
        await subscription.cancel();
        await source.dispose();
      });
      expect(source.current.cloudPreconfigured, isTrue);
      expect(source.current.cloudConfigured, isTrue);
      expect(source.current.cloudUrl, api.url);
      expect(emitted, isEmpty);
      expect(api.loadCalls, 0);

      // This startup failure test needs no permission dialogs or network polls.
      source.setForeground(false);
      await source.initialize();
      expect(source.current.loading, isFalse);
      expect(source.current.startupError, isNotEmpty);
      expect(api.loadCalls, 0);
      expect(source.current.cloudPreconfigured, isTrue);
      expect(source.current.cloudConfigured, isTrue);
      expect(emitted, isNotEmpty);
      expect(emitted, everyElement(isTrue));
    },
  );

  test(
    'a failed dashboard still publishes the actual signed-in account',
    () async {
      final storage = MemoryStorage();
      final source = SessionDataSource(storage: storage, robot: _Robot());
      final api = _Cloud(storage)..failDashboard = true;
      final data = CloudDataSource(source, api: api);
      addTearDown(() async {
        await data.dispose();
        await source.dispose();
      });
      await expectLater(
        CloudRepositoryImpl(source, data).signIn('x', 'y'),
        throwsA(isA<AppFailure>()),
      );
      expect(source.current.cloudSignedIn, isTrue);
      expect(source.current.cloudEmail, 'synthetic@example.invalid');
      expect(source.current.cloudError, 'Synthetic dashboard failure');
      expect(source.busy, isFalse);
    },
  );

  for (final staleError in [false, true]) {
    test(
      'late cloud ${staleError ? 'error' : 'result'} cannot repopulate a signed-out session',
      () async {
        final storage = MemoryStorage();
        final source = SessionDataSource(storage: storage, robot: _Robot());
        final api = _Cloud(storage)..authenticate();
        final pending = Completer<Map<String, dynamic>>();
        api.pendingDashboard = pending;
        final data = CloudDataSource(source, api: api)..publish();
        addTearDown(() async {
          await data.dispose();
          await source.dispose();
        });
        final polling = data.refreshCloud();
        await Future<void>.delayed(Duration.zero);
        await CloudRepositoryImpl(source, data).signOut();
        if (staleError) {
          pending.completeError(const AppFailure('Old account failure'));
        } else {
          pending.complete({
            'profile': {'friend_code': 'OLD'},
          });
        }
        await polling;
        expect(source.current.cloudSignedIn, isFalse);
        expect(source.current.dashboard, isEmpty);
        expect(source.current.cloudError, isEmpty);
      },
    );
  }

  test(
    'home projection ignores polling timestamps and keeps absent stats unknown',
    () async {
      final source = SessionDataSource(
        storage: MemoryStorage(),
        robot: _Robot(),
      );
      final repository = HomeRepositoryImpl(AppRepositoryImpl(source));
      expect(repository.current.completedSessions, isNull);
      final received = <HomeSummary>[];
      final subscription = repository.summaries.listen(received.add);
      source.applySnapshot(_snapshot(completed: 4));
      source.applySnapshot(
        _snapshot(
          completed: 4,
          receivedAt: DateTime.now().add(const Duration(milliseconds: 1)),
        ),
      );
      expect(received, hasLength(1));
      source.applySnapshot(_snapshot(completed: 5));
      expect(received, hasLength(2));
      expect(received.last.completedSessions, 5);
      await subscription.cancel();
      await source.dispose();
    },
  );
}
