import 'support/feature_harness.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mocktail/mocktail.dart';
import 'package:vimo/core/utils.dart';
import 'package:vimo/features/session/data/datasources/session_data_source.dart';
import 'package:vimo/features/connection/data/models/robot_snapshot_model.dart';
import 'package:vimo/features/session/data/repositories/app_repository_impl.dart';
import 'package:vimo/features/connection/data/datasources/robot_api.dart';
import 'package:vimo/features/session/domain/entities/app_session.dart';
import 'package:vimo/core/domain/entities/robot_models.dart';
import 'package:vimo/features/session/presentation/manager/app_bloc.dart';
import 'package:vimo/features/routines/data/repositories/routines_repository_impl.dart';
import 'support/memory_storage.dart';

class _CommandRepository extends Fake implements AllTestRepositories {
  final changes = StreamController<AppSession>.broadcast(sync: true);
  AppSession value = AppSession(loading: false);
  final gate = Completer<void>();
  int sends = 0;
  @override
  AppSession get current => value;
  @override
  Stream<AppSession> get sessions => changes.stream;
  @override
  Future<void> sendLocalMessage(String text) async {
    sends++;
    await gate.future;
  }
}

class _RoutineRobot extends RobotApi {
  _RoutineRobot()
    : super(
        client: MockClient(
          (_) async => throw StateError('Tests never contact a device'),
        ),
      );
  List<Routine> stored = [];
  List<Routine> readback = [];
  @override
  bool get configured => true;
  @override
  Future<void> syncTime() async {}
  @override
  Future<void> saveRoutines(List<Routine> routines) async {
    stored = List.of(routines);
  }

  @override
  Future<RobotSnapshot> state() async => _snapshot(readback);
}

RobotSnapshot _snapshot([List<Routine> routines = const []]) => RobotSnapshot(
  hardwareId: 'test-robot',
  profile: const RobotProfile(),
  focus: const FocusState(),
  routines: routines,
  receivedAt: DateTime.now(),
  clockReady: true,
  displayReady: true,
);

void main() {
  test('Clean Architecture dependency boundaries are enforced', () {
    final directive = RegExp(r"""(?:import|export)\s+['"]([^'"]+)""");
    final files = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'))
        .toList();
    final domainFiles = files.where(
      (file) => file.path.replaceAll('\\', '/').contains('/domain/'),
    );
    expect(domainFiles, isNotEmpty);
    for (final entity in domainFiles) {
      for (final line in directive.allMatches(entity.readAsStringSync())) {
        final uri = line.group(1)!;
        expect(
          uri.contains('/data/') ||
              uri.contains('/presentation/') ||
              uri.startsWith('package:flutter') ||
              uri.startsWith('dart:ui') ||
              uri.startsWith('dart:io'),
          isFalse,
          reason: entity.path + ': ' + uri,
        );
      }
    }
    final presentationFiles = files.where(
      (file) => file.path.replaceAll('\\', '/').contains('/presentation/'),
    );
    expect(presentationFiles, isNotEmpty);
    for (final file in presentationFiles) {
      expect(
        RegExp(
          r"""(?:import|export)\s+['"][^'"]*(?:/data/|/services/)""",
        ).hasMatch(file.readAsStringSync()),
        isFalse,
        reason: file.path,
      );
      expect(
        file.readAsStringSync().contains('AppController'),
        isFalse,
        reason: file.path,
      );
    }
    for (final name in [
      'session',
      'appearance',
      'home',
      'focus',
      'routines',
      'robot',
      'cloud',
      'connection',
      'pairing',
      'firmware',
      'shop',
    ]) {
      for (final layer in ['data', 'domain', 'presentation']) {
        expect(
          Directory('lib/features/$name/$layer').existsSync(),
          isTrue,
          reason: '$name owns its $layer layer',
        );
      }
    }
    expect(Directory('lib/features/parents').existsSync(), isFalse);
    for (final file in files) {
      for (final line in directive.allMatches(file.readAsStringSync())) {
        expect(
          line.group(1)!.contains('/features/parents/'),
          isFalse,
          reason: 'Retired Parents dependency in ${file.path}',
        );
      }
    }
  });

  test('State snapshots deep-freeze collections and have value equality', () {
    final routines = <Routine>[];
    final dashboard = <String, dynamic>{
      'friends': <Object>[
        {'name': 'علي'},
      ],
    };
    final snapshot = _snapshot(routines);
    final session = AppSession(
      loading: false,
      routines: routines,
      dashboard: dashboard,
      snapshot: snapshot,
    );
    routines.add(
      const Routine(
        id: 'later',
        title: 'ماء',
        minute: 720,
        days: 127,
        action: 'water',
      ),
    );
    (dashboard['friends'] as List).clear();
    expect(session.routines, isEmpty);
    expect(session.snapshot!.routines, isEmpty);
    expect(session.friends.single['name'], 'علي');
    expect(() => session.routines.clear(), throwsUnsupportedError);
    expect(
      () => (session.dashboard['friends'] as List).clear(),
      throwsUnsupportedError,
    );
    expect(AppSession(loading: false), AppSession(loading: false));
  });

  test(
    'Bloc rejects duplicate commands while a previous write is pending',
    () async {
      final repository = _CommandRepository();
      final bloc = AppBloc(makeTestUseCases(repository));
      final first = bloc.sendLocalMessage('تذكير قصير');
      await expectLater(
        bloc.sendLocalMessage('تكرار'),
        throwsA(isA<AppFailure>()),
      );
      await Future<void>.delayed(Duration.zero);
      expect(repository.sends, 1);
      repository.gate.complete();
      await first;
      await bloc.close();
      await repository.changes.close();
    },
  );

  test(
    'Use case rejects empty/long local messages without touching a device',
    () async {
      final repository = _CommandRepository();
      final cases = makeTestUseCases(repository);
      await expectLater(
        cases.robot.sendLocalMessage('   '),
        throwsA(isA<AppFailure>()),
      );
      await expectLater(
        cases.robot.sendLocalMessage(List.filled(101, 'م').join()),
        throwsA(isA<AppFailure>()),
      );
      expect(repository.sends, 0);
      await repository.changes.close();
    },
  );

  test(
    'Exclusive repository operation releases busy after a network failure',
    () async {
      final source = SessionDataSource(storage: MemoryStorage());
      final repository = AppRepositoryImpl(source);
      final observed = <bool>[];
      final subscription = repository.sessions.listen(
        (s) => observed.add(s.busy),
      );
      await expectLater(
        source.runExclusive<void>(() async {
          expect(repository.current.busy, isTrue);
          throw const AppFailure('خطأ شبكة');
        }),
        throwsA(isA<AppFailure>()),
      );
      expect(repository.current.busy, isFalse);
      expect(observed, [true, false]);
      await subscription.cancel();
      await repository.dispose();
    },
  );

  test(
    'Routine sync preserves pending edits unless device readback matches',
    () async {
      const routine = Routine(
        id: 'test-id',
        title: 'ماء',
        minute: 780,
        days: 127,
        action: 'water',
      );
      final robot = _RoutineRobot();
      final storage = MemoryStorage();
      final source = SessionDataSource(storage: storage, robot: robot)
        ..loading = false;
      source.connection.snapshot = _snapshot();
      source.local.routines = [routine];
      source.local.routinesDirty = true;
      final repository = AppRepositoryImpl(source);
      final routines = RoutinesRepositoryImpl(source);
      await expectLater(routines.syncRoutines(), throwsA(isA<AppFailure>()));
      expect(repository.current.routinesDirty, isTrue);
      expect(repository.current.busy, isFalse);
      expect(robot.stored.single.minute, 780);
      robot.readback = [routine];
      await routines.syncRoutines();
      expect(repository.current.routinesDirty, isFalse);
      expect((await storage.readJson('local'))['routines_dirty'], isFalse);
      await repository.dispose();
    },
  );

  test(
    'DTO migration preserves firmware fields and 24-hour wire minutes',
    () async {
      final routine = RoutineMapper.fromJson({
        'id': 'stable',
        'title': 'استراحة',
        'minute': 780,
        'days': 31,
        'action': 'break',
        'enabled': false,
      });
      expect(routine.timeLabel, '01:00 PM');
      expect(RoutineMapper.toJson(routine), {
        'id': 'stable',
        'title': 'استراحة',
        'minute': 780,
        'days': 31,
        'action': 'break',
        'enabled': false,
      });
      final requests = <http.Request>[];
      final api = RobotApi(
        client: MockClient((request) async {
          requests.add(request);
          return http.Response('{"ok":true}', 200);
        }),
      );
      api.configure('192.168.1.20', List.filled(64, 'a').join());
      await api.saveProfile(
        const RobotProfile(name: 'VIMO', personality: 'calm'),
      );
      expect(requests.single.url.path, '/v1/profile');
      expect(
        requests.single.headers['X-Device-Key'],
        List.filled(64, 'a').join(),
      );
      final body = jsonDecode(requests.single.body) as Map;
      expect(body['name'], 'VIMO');
      expect(body['personality'], 'calm');
      expect(body['request_id'], isNotEmpty);
      api.dispose();
    },
  );
}
