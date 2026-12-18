import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:vimo/core/domain/entities/robot_models.dart';
import 'package:vimo/features/connection/data/datasources/robot_api.dart';
import 'package:vimo/features/connection/data/models/robot_snapshot_model.dart';
import 'package:vimo/features/parents/data/datasources/parents_device_source.dart';
import 'package:vimo/features/parents/data/datasources/parents_remote_data_source.dart';
import 'package:vimo/features/parents/data/repositories/parents_repository_impl.dart';
import 'package:vimo/features/parents/domain/entities/parents_models.dart';
import 'package:vimo/features/session/data/datasources/session_data_source.dart';

import '../support/memory_storage.dart';
import 'parents_test_support.dart';

const _host = '192.168.1.60';
const _identity = 'aabb';
const _device = ParentsDevice(host: _host, identity: _identity);
const _ticket = '0123456789abcdef0123456789abcdef';
const _token = 'abcdef0123456789abcdef0123456789';

http.Response _json(Map<String, Object?> value, [int status = 200]) =>
    http.Response(
      jsonEncode(value),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

Map<String, Object?> _state([String identity = _identity]) => {
  'product': 'nuno',
  'protocol_version': 1,
  'hardware_id': identity,
  'clock_ready': false,
  'display_ready': true,
  'firmware': '1.8.1',
};

/// Use the real coordinator's TTL and exclusive arbitration. Aging only the
/// immutable receipt timestamp simulates its 13-second-old authenticated
/// snapshot without sleeping or replacing the coordinator with a fake.
class _Harness {
  _Harness() {
    final robot = RobotApi(
      client: MockClient((request) async {
        requests.add(request);
        expect(session.busy, isTrue);
        expect(request.method, 'GET');
        expect(request.url.path, '/v1/state');
        expect(request.headers['X-Device-Key'], 'a' * 64);
        expect(request.headers.containsKey('X-Kids-Session'), isFalse);
        return await (stateReply?.call(request) ?? _json(_state()));
      }),
    )..configure(_host, 'a' * 64);
    session = SessionDataSource(storage: MemoryStorage(), robot: robot);
    session.connection
      ..host = _host
      ..pairedId = _identity
      ..pairedKey = 'a' * 64;
    session.applySnapshot(RobotSnapshotMapper.fromJson(_state()));
    source = SessionParentsDeviceSource(session);
  }

  late final SessionDataSource session;
  late final SessionParentsDeviceSource source;
  final requests = <http.Request>[];
  FutureOr<http.Response> Function(http.Request)? stateReply;

  void ageSnapshot() {
    final prior = session.connection.snapshot!;
    session.connection.snapshot = RobotSnapshot(
      hardwareId: prior.hardwareId,
      profile: prior.profile,
      focus: prior.focus,
      routines: prior.routines,
      receivedAt: DateTime.now().subtract(const Duration(seconds: 13)),
      clockReady: prior.clockReady,
      displayReady: prior.displayReady,
      firmware: prior.firmware,
    );
    session.notify();
  }

  Future<void> close() => session.dispose();
}

void main() {
  late _Harness harness;
  setUp(() => harness = _Harness());
  tearDown(() => harness.close());

  test(
    'real session keeps 13-second pending parent authentication and renews state before unlock',
    () async {
      final requests = <http.Request>[];
      final changes = <ParentsDevice?>[];
      final access = <ParentsAccessEvent>[];
      final subscription = harness.source.changes.listen(changes.add);
      addTearDown(subscription.cancel);
      final repository = ParentsRepositoryImpl(
        devices: harness.source,
        pause: (_) async {
          expect(harness.session.busy, isTrue);
          harness.ageSnapshot();
          expect(harness.session.connected, isFalse);
        },
        remote: ParentsRemoteDataSource(
          clientFactory: () => MockClient((request) async {
            requests.add(request);
            expect(request.headers.containsKey('X-Device-Key'), isFalse);
            if (request.url.path == '/v1/kids/login') {
              return _json({
                'ok': true,
                'pending': true,
                'request_id': _ticket,
              }, 202);
            }
            if (request.url.path == '/v1/kids/auth') {
              expect(request.url.queryParameters['request_id'], _ticket);
              return _json({
                'ok': true,
                'pending': false,
                'token': _token,
                'expires_seconds': 600,
              });
            }
            if (request.url.path == '/v1/kids/settings') {
              expect(request.headers['X-Kids-Session'], _token);
              return _json(settingsReply());
            }
            return _json({'ok': true});
          }),
        ),
      );
      addTearDown(repository.dispose);
      final accessSubscription = repository.accessChanges.listen(access.add);
      addTearDown(accessSubscription.cancel);

      expect(await repository.login('012345'), parentsSnapshot);
      expect(
        requests.map((request) => '${request.method} ${request.url.path}'),
        ['POST /v1/kids/login', 'GET /v1/kids/auth', 'GET /v1/kids/settings'],
      );
      expect(harness.requests, hasLength(1));
      expect(harness.source.current, _device);
      expect(harness.session.busy, isFalse);
      expect(harness.session.connected, isTrue);
      expect(harness.session.connection.snapshot!.clockReady, isFalse);
      expect(changes, everyElement(_device));
      expect(access, isEmpty);
      // The renewed snapshot remains usable after exclusive ownership ends.
      expect(await repository.refresh(), parentsSnapshot);
    },
  );

  test(
    'normal fresh operations do not add an unnecessary state read',
    () async {
      expect(await harness.source.exclusive(() async => 7), 7);
      expect(harness.requests, isEmpty);
      expect(harness.source.current, _device);
      expect(harness.session.busy, isFalse);
    },
  );

  test('a stale snapshot cannot start a parent operation', () async {
    harness.ageSnapshot();
    var called = false;
    await expectLater(
      harness.source.exclusive(() async => called = true),
      failsWith('disconnected'),
    );
    expect(called, isFalse);
    expect(harness.requests, isEmpty);
    expect(harness.source.current, isNull);
  });

  test(
    'another operation cannot borrow a parent transaction TTL exemption',
    () async {
      final release = Completer<void>();
      final entered = Completer<void>();
      final first = harness.source.exclusive(() async {
        harness.ageSnapshot();
        entered.complete();
        await release.future;
      });
      await entered.future;
      await expectLater(
        harness.source.exclusive(() async {}),
        failsWith('app_busy'),
      );
      expect(harness.source.current, _device);
      release.complete();
      await first;
      expect(harness.session.connected, isTrue);
      expect(harness.requests, hasLength(1));
    },
  );

  final invalidations = <String, void Function(SessionDataSource)>{
    'connection error': (session) => session.connection.error = 'lost link',
    'forgotten key': (session) => session.robot.clear(),
    'missing snapshot': (session) => session.connection.snapshot = null,
    'changed host': (session) =>
        session.robot.configure('192.168.1.61', 'a' * 64),
    'changed identity': (session) => session.applySnapshot(
      RobotSnapshotMapper.fromJson(_state('other-device')),
    ),
    'provisioning': (session) => session.setProvisioning(true),
    'background': (session) => session.setForeground(false),
    'invalidated generation': (session) => session.invalidateConnection(),
  };
  for (final invalidation in invalidations.entries) {
    test('${invalidation.key} revokes the owned transaction', () async {
      await expectLater(
        harness.source.exclusive(() async {
          harness.ageSnapshot();
          invalidation.value(harness.session);
          harness.session.notify();
          expect(harness.source.current, isNot(_device));
          return 'not a confirmed result';
        }),
        failsWith('disconnected'),
      );
      expect(harness.requests, isEmpty);
      expect(harness.session.busy, isFalse);
      if (invalidation.key == 'connection error') {
        expect(harness.session.connection.error, 'lost link');
      }
    });
  }

  test(
    'a new hardware identity in the renewal response is never applied',
    () async {
      harness.stateReply = (_) => _json(_state('wrong-device'));
      await expectLater(
        harness.source.exclusive(() async {
          harness.ageSnapshot();
          return 'parent result';
        }),
        failsWith('disconnected'),
      );
      expect(harness.session.connection.snapshot!.hardwareId, _identity);
      expect(harness.session.connected, isFalse);
      expect(harness.source.current, isNull);
    },
  );

  test(
    'lifecycle or error changes during renewal cannot be cleared by a late reply',
    () async {
      harness.stateReply = (_) {
        harness.session.connection.error = 'link changed during state read';
        harness.session.notify();
        return _json(_state());
      };
      await expectLater(
        harness.source.exclusive(() async {
          harness.ageSnapshot();
          return 'parent result';
        }),
        failsWith('disconnected'),
      );
      expect(
        harness.session.connection.error,
        'link changed during state read',
      );
      expect(harness.session.connected, isFalse);
      expect(harness.source.current, isNull);
    },
  );

  test(
    'renewal failure reports unknown confirmation without repeating the action',
    () async {
      var actions = 0;
      harness.stateReply = (_) => throw http.ClientException('offline');
      await expectLater(
        harness.source.exclusive(() async {
          actions++;
          harness.ageSnapshot();
          return 'parent result';
        }),
        failsWith('connection_unconfirmed'),
      );
      expect(actions, 1);
      expect(harness.requests, hasLength(1));
      expect(harness.source.current, isNull);
      expect(harness.session.connected, isFalse);
    },
  );

  test('a failed renewal preserves the original PIN rejection', () async {
    const rejected = ParentsFailure('invalid_pin', 'رمز الأهل غير صحيح.');
    harness.stateReply = (_) => throw http.ClientException('offline');
    await expectLater(
      harness.source.exclusive<void>(() async {
        harness.ageSnapshot();
        throw rejected;
      }),
      throwsA(same(rejected)),
    );
    expect(harness.requests, hasLength(1));
    expect(harness.source.current, isNull);
    expect(harness.session.busy, isFalse);
  });

  test(
    'a PIN rejection can renew read-only connectivity without swallowing the failure',
    () async {
      const rejected = ParentsFailure('invalid_pin', 'رمز الأهل غير صحيح.');
      await expectLater(
        harness.source.exclusive<void>(() async {
          harness.ageSnapshot();
          throw rejected;
        }),
        throwsA(same(rejected)),
      );
      expect(harness.requests, hasLength(1));
      expect(harness.source.current, _device);
      expect(harness.session.connected, isTrue);
    },
  );
}
