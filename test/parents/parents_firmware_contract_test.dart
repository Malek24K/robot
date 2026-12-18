import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:vimo/features/parents/data/datasources/parents_device_source.dart';
import 'package:vimo/features/parents/data/datasources/parents_remote_data_source.dart';
import 'package:vimo/features/parents/data/models/parents_models.dart';
import 'package:vimo/features/parents/data/repositories/parents_repository_impl.dart';
import 'package:vimo/features/parents/domain/entities/parents_models.dart';

import 'parents_test_support.dart';

class _FixtureDevice implements ParentsDeviceSource {
  @override
  ParentsDevice get current =>
      const ParentsDevice(host: '192.168.1.23', identity: 'fixture-robot');
  @override
  Stream<ParentsDevice?> get changes => const Stream.empty();
  @override
  Future<T> exclusive<T>(Future<T> Function() action) => action();
}

void main() {
  final installed = File(
    'test/vimo_wifi_fix/parents/fixtures/runtime_v181.json',
  );
  final path = installed.existsSync()
      ? installed
      : File('test/parents/fixtures/runtime_v181.json');
  final fixture = jsonDecode(path.readAsStringSync()) as Map<String, dynamic>;
  final cases = {
    for (final item in fixture['cases'] as List)
      (item as Map<String, dynamic>)['name'] as String: item,
  };
  Map<String, dynamic> body(String name) =>
      cases[name]!['body'] as Map<String, dynamic>;
  http.Response response(String name) => http.Response(
    jsonEncode(body(name)),
    cases[name]!['status_code'] as int,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );

  test(
    'actual KidsRuntime status/settings JSON decodes in Flutter without adapted fields',
    () {
      expect(cases, hasLength(11));
      expect(
        ParentsMapper.status(body('unconfigured_status')).configured,
        isFalse,
      );
      expect(
        ParentsMapper.status(body('configured_status')).configured,
        isTrue,
      );
      final value = ParentsMapper.snapshot(body('parents_settings'));
      expect(
        value.settings.profile,
        const ChildProfile(name: 'Test child', age: 8, language: 'en'),
      );
      expect(value.settings.dailyMinutes, 180);
      expect(value.settings.breakMinutes, 40);
      expect(value.settings.bedtimeStart, 1320);
      expect(value.settings.bedtimeEnd, 420);
      expect(value.active, isTrue);
      expect(value.remainingSeconds, 10797);
      expect(value.progress.xp, 0);
      expect(value.progress.level, 1);
      expect(value.breakDurationSeconds, 120);
      expect(value.passiveBuzzer, isTrue);
      final provenance = fixture['_meta'] as Map<String, dynamic>;
      expect(
        (provenance['source_sha256'] as Map)['VIMO_ESP32C3/kids/KidsRuntime.h'],
        matches(RegExp(r'^[0-9a-f]{64}$')),
      );
    },
  );

  test(
    'actual pending/final auth responses complete one Flutter repository login',
    () async {
      final requests = <http.Request>[];
      var polls = 0;
      final remote = ParentsRemoteDataSource(
        clientFactory: () => MockClient((request) async {
          requests.add(request);
          switch ('${request.method} ${request.url.path}') {
            case 'POST /v1/kids/login':
              return response('login_pending');
            case 'GET /v1/kids/auth':
              expect(
                request.url.queryParameters['request_id'],
                body('login_pending')['request_id'],
              );
              return response(polls++ == 0 ? 'auth_pending' : 'auth_success');
            case 'GET /v1/kids/settings':
              expect(
                request.headers['X-Kids-Session'],
                body('auth_success')['token'],
              );
              return response('parents_settings');
            case 'POST /v1/kids/logout':
              return http.Response('{"ok":true}', 200);
            default:
              throw StateError('Unexpected request in contract fixture');
          }
        }),
      );
      final repository = ParentsRepositoryImpl(
        devices: _FixtureDevice(),
        remote: remote,
        pause: (_) async {},
      );
      addTearDown(repository.dispose);
      final result = await repository.login('246810');
      expect(result, ParentsMapper.snapshot(body('parents_settings')));
      expect(polls, 2);
      expect(
        requests.where(
          (request) =>
              request.method == 'POST' && request.url.path == '/v1/kids/login',
        ),
        hasLength(1),
      );
    },
  );

  test(
    'actual firmware errors retain wrong PIN, physical gate, expiry and cooldown meaning',
    () async {
      for (final entry in {
        'unauthorized_settings': 'parent_login_required',
        'physical_setup_required': 'physical_setup_required',
        'incorrect_pin': 'incorrect_pin',
        'pin_cooldown': 'try_later',
        'expired_settings': 'parent_login_required',
      }.entries) {
        final remote = ParentsRemoteDataSource(
          clientFactory: () => MockClient((_) async => response(entry.key)),
        );
        addTearDown(remote.dispose);
        await expectLater(
          remote.request('192.168.1.23', 'GET', '/v1/kids/settings'),
          failsWith(entry.value),
        );
      }
      expect(body('pin_cooldown')['retry_after_seconds'], 300);
      expect(body('auth_success')['expires_seconds'], 600);
      expect(body('auth_success')['pending'], isFalse);
    },
  );
}
