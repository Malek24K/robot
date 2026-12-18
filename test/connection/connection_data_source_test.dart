import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:vimo/features/connection/data/datasources/robot_api.dart';
import 'package:vimo/features/connection/data/datasources/connection_data_source.dart';
import 'package:vimo/features/connection/data/datasources/robot_discovery.dart';
import 'package:vimo/features/session/data/datasources/session_data_source.dart';
import 'package:vimo/features/pairing/domain/entities/setup_models.dart';

import '../support/memory_storage.dart';

const _host = '192.168.1.60';
final _key = 'a' * 64;
http.Response _state({String id = 'aabb', String product = 'nuno'}) =>
    http.Response(
      jsonEncode({
        'product': product,
        'protocol_version': 1,
        'hardware_id': id,
        'clock_ready': true,
        'display_ready': true,
        'firmware': '1.7.9',
      }),
      200,
    );

class _Discovery extends RobotDiscoveryClient {
  bool valid = true;
  String? found;
  int verifies = 0, finds = 0;
  @override
  Future<bool> verify(
    String host,
    String id,
    String key, {
    bool Function()? cancelled,
    Duration? timeout,
  }) async {
    verifies++;
    return valid;
  }

  @override
  Future<String?> find(
    String id,
    String key, {
    bool Function()? cancelled,
  }) async {
    finds++;
    return found;
  }
}

void main() {
  test(
    'existing secure pairing records restore and retain the exact storage schema',
    () async {
      final storage = MemoryStorage();
      storage.values['host'] = _host;
      storage.secrets['paired_device'] = jsonEncode({
        'id': 'aabb',
        'key': _key,
      });
      final session = SessionDataSource(storage: storage);
      addTearDown(session.dispose);
      final source = ConnectionDataSource(
        session,
        ensureNetworkAccess: (_) async {},
      );
      await source.initialize();
      expect(session.connection.pairedByPhone, isTrue);
      expect(session.connection.host, _host);
      expect(session.robot.host, _host);
      await source.rememberPendingPairing(
        PairedRobot(id: 'aabb', key: _key, host: _host),
      );
      expect(jsonDecode(storage.secrets['pending_wifi_setup']!), {
        'id': 'aabb',
        'key': _key,
        'host': _host,
      });
      expect(session.connection.hasPendingPairing, isTrue);
    },
  );
  test(
    'manual reconnect reads/syncs the saved endpoint without empty-ID discovery',
    () async {
      final requests = <String>[];
      final robot = RobotApi(
        client: MockClient((request) async {
          requests.add('${request.method} ${request.url.path}');
          expect(request.url.host, _host);
          expect(request.headers['X-Device-Key'], _key);
          return request.url.path == '/v1/state'
              ? _state()
              : http.Response('{"ok":true}', 200);
        }),
      )..configure(_host, _key);
      final storage = MemoryStorage();
      final session = SessionDataSource(storage: storage, robot: robot);
      addTearDown(session.dispose);
      session.connection.host = _host;
      final discovery = _Discovery();
      final source = ConnectionDataSource(
        session,
        discovery: discovery,
        ensureNetworkAccess: (_) async {},
      );
      await source.completePairing();
      expect(requests, ['GET /v1/state', 'POST /v1/time', 'GET /v1/state']);
      expect(discovery.verifies, 0);
      expect(discovery.finds, 0);
      expect(session.connected, isTrue);
      expect(storage.secrets.containsKey('paired_device'), isFalse);
    },
  );

  test(
    'manual reconnect validates protocol before changing the clock',
    () async {
      final requests = <String>[];
      final robot = RobotApi(
        client: MockClient((request) async {
          requests.add(request.url.path);
          return _state(product: 'unknown');
        }),
      )..configure(_host, _key);
      final session = SessionDataSource(storage: MemoryStorage(), robot: robot);
      addTearDown(session.dispose);
      final source = ConnectionDataSource(
        session,
        ensureNetworkAccess: (_) async {},
      );
      await expectLater(source.completePairing(), throwsException);
      expect(requests, ['/v1/state']);
      expect(session.connected, isFalse);
    },
  );

  test(
    'paired reconnect never sends saved key if address proof fails',
    () async {
      var requests = 0;
      final robot = RobotApi(
        client: MockClient((request) async {
          requests++;
          return _state();
        }),
      )..configure(_host, _key);
      final session = SessionDataSource(storage: MemoryStorage(), robot: robot);
      addTearDown(session.dispose);
      session.connection
        ..host = _host
        ..pairedId = 'aabb'
        ..pairedKey = _key;
      final discovery = _Discovery()..valid = false;
      final source = ConnectionDataSource(
        session,
        discovery: discovery,
        ensureNetworkAccess: (_) async {},
      );
      await expectLater(source.completePairing(), throwsException);
      expect(discovery.verifies, 1);
      expect(discovery.finds, 1);
      expect(requests, 0);
    },
  );

  test(
    'new pairing generation cancels stale state before time sync or publish',
    () async {
      final pending = Completer<http.Response>();
      final requests = <String>[];
      final robot = RobotApi(
        client: MockClient((request) async {
          requests.add(request.url.path);
          return pending.future;
        }),
      )..configure(_host, _key);
      final session = SessionDataSource(storage: MemoryStorage(), robot: robot);
      addTearDown(session.dispose);
      final source = ConnectionDataSource(
        session,
        ensureNetworkAccess: (_) async {},
      );
      final complete = source.completePairing();
      await Future<void>.delayed(Duration.zero);
      session.setProvisioning(true);
      pending.complete(_state());
      await complete;
      expect(requests, ['/v1/state']);
      expect(session.connection.snapshot, isNull);
    },
  );

  test('late second state cannot restore a forgotten robot snapshot', () async {
    final pending = Completer<http.Response>();
    var stateCalls = 0;
    final robot = RobotApi(
      client: MockClient((request) async {
        if (request.url.path == '/v1/state') {
          stateCalls++;
          return stateCalls == 2 ? pending.future : _state();
        }
        return http.Response('{"ok":true}', 200);
      }),
    )..configure(_host, _key);
    final storage = MemoryStorage();
    final session = SessionDataSource(storage: storage, robot: robot);
    addTearDown(session.dispose);
    final source = ConnectionDataSource(
      session,
      ensureNetworkAccess: (_) async {},
    );
    final complete = source.completePairing();
    while (stateCalls < 2) {
      await Future<void>.delayed(Duration.zero);
    }
    await source.forgetRobot();
    pending.complete(_state());
    await complete;
    expect(session.connection.snapshot, isNull);
    expect(robot.configured, isFalse);
    expect(storage.secrets, isEmpty);
  });
}
