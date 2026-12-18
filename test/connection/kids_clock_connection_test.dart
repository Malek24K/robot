import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:vimo/core/utils.dart';
import 'package:vimo/features/connection/data/datasources/connection_data_source.dart';
import 'package:vimo/features/connection/data/datasources/robot_api.dart';
import 'package:vimo/features/connection/data/datasources/robot_discovery.dart';
import 'package:vimo/features/session/data/datasources/session_data_source.dart';

import '../support/memory_storage.dart';

class _SavedDeviceProof extends RobotDiscoveryClient {
  @override
  Future<bool> verify(
    String host,
    String id,
    String key, {
    bool Function()? cancelled,
    Duration? timeout,
  }) async => host == '192.168.1.60' && id == 'aabb';
}

void main() {
  SessionDataSource makeSession(
    List<String> requests, {
    int timeStatus = 423,
    String timeError = 'kids_parent_exit_required',
    String hardwareId = 'aabb',
  }) {
    final robot = RobotApi(
      client: MockClient((request) async {
        requests.add('${request.method} ${request.url.path}');
        expect(request.headers['X-Device-Key'], 'a' * 64);
        if (request.url.path == '/v1/state') {
          return http.Response(
            jsonEncode({
              'product': 'nuno',
              'protocol_version': 1,
              'hardware_id': hardwareId,
              'clock_ready': false,
              'display_ready': true,
              'firmware': '1.8.1',
            }),
            200,
          );
        }
        if (request.url.path == '/v1/time') {
          return http.Response(
            jsonEncode({'ok': false, 'error': timeError}),
            timeStatus,
          );
        }
        throw StateError('Unexpected request');
      }),
    )..configure('192.168.1.60', 'a' * 64);
    final session = SessionDataSource(storage: MemoryStorage(), robot: robot);
    session.connection
      ..host = '192.168.1.60'
      ..pairedId = 'aabb'
      ..pairedKey = 'a' * 64;
    addTearDown(session.dispose);
    return session;
  }

  test(
    'reconnect to locked KIDS after reboot keeps authenticated state connected',
    () async {
      final requests = <String>[];
      final session = makeSession(requests);
      final source = ConnectionDataSource(
        session,
        discovery: _SavedDeviceProof(),
        ensureNetworkAccess: (_) async {},
      );
      await source.completePairing();
      expect(session.connected, isTrue);
      expect(session.connection.snapshot?.clockReady, isFalse);
      expect(requests, ['GET /v1/state', 'POST /v1/time']);
    },
  );

  test(
    'background refresh with clock not ready preserves KIDS read-only connectivity',
    () async {
      final requests = <String>[];
      final session = makeSession(requests);
      final source = ConnectionDataSource(
        session,
        discovery: _SavedDeviceProof(),
        ensureNetworkAccess: (_) async {},
      );
      await source.refreshRobot(throwErrors: true);
      expect(session.connected, isTrue);
      expect(session.connection.error, isEmpty);
      expect(session.connection.snapshot?.clockReady, isFalse);
      expect(requests, ['GET /v1/state', 'POST /v1/time']);
    },
  );

  test(
    'time-sync401 still fails and cannot become a connected KIDS session',
    () async {
      final session = makeSession(
        [],
        timeStatus: 401,
        timeError: 'unauthorized',
      );
      final source = ConnectionDataSource(
        session,
        discovery: _SavedDeviceProof(),
        ensureNetworkAccess: (_) async {},
      );
      await expectLater(
        source.completePairing(),
        throwsA(isA<AppFailure>().having((e) => e.code, 'HTTP status', 401)),
      );
      expect(session.connected, isFalse);
    },
  );

  test('other423 lock reasons are not silently swallowed', () async {
    final session = makeSession([], timeError: 'another_lock');
    final source = ConnectionDataSource(
      session,
      discovery: _SavedDeviceProof(),
      ensureNetworkAccess: (_) async {},
    );
    await expectLater(
      source.completePairing(),
      throwsA(isA<AppFailure>().having((e) => e.code, 'HTTP status', 423)),
    );
    expect(session.connected, isFalse);
  });

  test('identity mismatch remains fatal before attempting the clock', () async {
    final requests = <String>[];
    final session = makeSession(requests, hardwareId: 'deadbeef');
    final source = ConnectionDataSource(
      session,
      discovery: _SavedDeviceProof(),
      ensureNetworkAccess: (_) async {},
    );
    await expectLater(source.completePairing(), throwsA(isA<AppFailure>()));
    expect(session.connected, isFalse);
    expect(requests, ['GET /v1/state']);
  });
}
