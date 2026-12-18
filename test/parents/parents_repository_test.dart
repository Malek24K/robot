import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:vimo/features/parents/data/datasources/child_name_renderer.dart';
import 'package:vimo/features/parents/data/datasources/parents_device_source.dart';
import 'package:vimo/features/parents/data/datasources/parents_remote_data_source.dart';
import 'package:vimo/features/parents/data/repositories/parents_repository_impl.dart';
import 'package:vimo/features/parents/domain/entities/parents_models.dart';

import 'parents_test_support.dart';

const _ticket = '0123456789abcdef0123456789abcdef';
const _token = 'abcdef0123456789abcdef0123456789';
const _replacement = 'fedcba9876543210fedcba9876543210';

http.Response _json(Map<String, Object?> value, [int status = 200]) =>
    http.Response(
      jsonEncode(value),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
http.Response _pending() =>
    _json({'ok': true, 'pending': true, 'request_id': _ticket}, 202);
http.Response _authenticated([String token = _token]) => _json({
  'ok': true,
  'pending': false,
  'token': token,
  'expires_seconds': 600,
});

class _Devices implements ParentsDeviceSource {
  final events = StreamController<ParentsDevice?>.broadcast(sync: true);
  @override
  ParentsDevice? current = const ParentsDevice(
    host: '192.168.1.23',
    identity: 'robot-A',
  );
  int exclusiveCalls = 0;
  @override
  Stream<ParentsDevice?> get changes => events.stream;
  @override
  Future<T> exclusive<T>(Future<T> Function() action) {
    exclusiveCalls++;
    return action();
  }

  void update(ParentsDevice? device) {
    current = device;
    events.add(device);
  }
}

class _Renderer implements ChildNameRenderer {
  final names = <String>[];
  final bitmap = base64Encode(List<int>.filled(256, 0xa5));
  @override
  Future<String> render(String name) async {
    names.add(name);
    return bitmap;
  }
}

class _Harness {
  _Harness() {
    repository = ParentsRepositoryImpl(
      devices: devices,
      renderer: renderer,
      remote: ParentsRemoteDataSource(clientFactory: () => MockClient(handle)),
      now: () => clock,
      pause: (duration) async {
        clock = clock.add(duration);
      },
    );
  }
  final devices = _Devices();
  final renderer = _Renderer();
  final requests = <http.Request>[];
  final routes = <String, FutureOr<http.Response> Function(http.Request)>{};
  DateTime clock = DateTime.utc(2026, 11, 22, 12);
  late final ParentsRepositoryImpl repository;

  Future<http.Response> handle(http.Request request) async {
    requests.add(request);
    final key = '${request.method} ${request.url.path}';
    final custom = routes[key];
    if (custom != null) return custom(request);
    if (request.method == 'POST' &&
        const [
          '/v1/kids/login',
          '/v1/kids/enroll',
          '/v1/kids/pin',
        ].contains(request.url.path)) {
      return _pending();
    }
    if (key == 'GET /v1/kids/auth') return _authenticated();
    if (key == 'GET /v1/kids/settings') return _json(settingsReply());
    if (key == 'GET /v1/kids/status')
      return _json({
        'ok': true,
        'configured': true,
        'active': true,
        'parent_window': false,
        'locked_reason': 'none',
      });
    return _json({'ok': true});
  }

  List<http.Request> matching(String method, String path) => requests
      .where(
        (request) =>
            request.method == method && request.url.path == '/v1/kids/$path',
      )
      .toList();
  Future<void> close() async {
    await repository.dispose();
    await devices.events.close();
  }
}

void main() {
  late _Harness harness;
  setUp(() {
    harness = _Harness();
  });
  tearDown(() => harness.close());

  test(
    'one login POST, same auth ticket across lost reads, token only after final confirmation',
    () async {
      var polls = 0;
      harness.routes['GET /v1/kids/auth'] = (request) {
        polls++;
        expect(request.url.queryParameters, {'request_id': _ticket});
        expect(request.headers.containsKey('X-Kids-Session'), isFalse);
        expect(harness.matching('GET', 'settings'), isEmpty);
        if (polls == 1) throw http.ClientException('temporary response loss');
        if (polls == 2) return _json({'ok': true, 'pending': true}, 202);
        return _authenticated();
      };
      expect(await harness.repository.login('012345'), parentsSnapshot);
      expect(harness.matching('POST', 'login'), hasLength(1));
      expect(harness.matching('GET', 'auth'), hasLength(3));
      expect(
        harness.matching('GET', 'settings').single.headers['X-Kids-Session'],
        _token,
      );
      expect(harness.devices.exclusiveCalls, 1);
    },
  );

  test(
    'lost PIN POST is not retried or treated as an authenticated session',
    () async {
      harness.routes['POST /v1/kids/login'] = (_) =>
          throw http.ClientException('lost POST reply');
      await expectLater(
        harness.repository.login('012345'),
        failsWith('network'),
      );
      expect(harness.matching('POST', 'login'), hasLength(1));
      expect(harness.matching('GET', 'auth'), isEmpty);
      await expectLater(
        harness.repository.refresh(),
        failsWith('parent_login_required'),
      );
      expect(harness.matching('GET', 'settings'), isEmpty);
    },
  );

  test(
    'pending authentication has a total bounded deadline without mutation retry',
    () async {
      harness.routes['GET /v1/kids/auth'] = (_) =>
          _json({'ok': true, 'pending': true}, 202);
      await expectLater(
        harness.repository.login('012345'),
        failsWith('authentication_timeout'),
      );
      expect(harness.matching('POST', 'login'), hasLength(1));
      expect(harness.matching('GET', 'auth').length, inInclusiveRange(90, 100));
      expect(harness.matching('GET', 'settings'), isEmpty);
    },
  );

  test(
    'invalid auth tickets and malformed final tokens never unlock the repository',
    () async {
      harness.routes['POST /v1/kids/login'] = (_) =>
          _json({'ok': true, 'pending': true, 'request_id': 'bad'}, 202);
      await expectLater(
        harness.repository.login('012345'),
        failsWith('invalid_response'),
      );
      expect(harness.matching('GET', 'auth'), isEmpty);
      harness.routes.remove('POST /v1/kids/login');
      harness.routes['GET /v1/kids/auth'] = (_) => _json({
        'ok': true,
        'pending': false,
        'token': 'short',
        'expires_seconds': 600,
      });
      await expectLater(
        harness.repository.login('012345'),
        failsWith('invalid_response'),
      );
      expect(harness.matching('GET', 'settings'), isEmpty);
    },
  );

  test(
    'enrollment sends six digit physical code, local 256-byte bitmap and clock',
    () async {
      const profile = ChildProfile(name: 'ليان', age: 7);
      await harness.repository.enroll(
        profile: profile,
        code: '123456',
        pin: '012345',
      );
      final request = harness.matching('POST', 'enroll').single;
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(body.keys.toSet(), {
        'name',
        'age',
        'language',
        'name_bitmap',
        'epoch_ms',
        'timezone_offset_minutes',
        'code',
        'pin',
      });
      expect(body['code'], '123456');
      expect(body['pin'], '012345');
      expect(base64Decode(body['name_bitmap'] as String), hasLength(256));
      expect(body['timezone_offset_minutes'], 0);
      expect(
        body['epoch_ms'],
        DateTime.utc(2026, 11, 22, 12).millisecondsSinceEpoch,
      );
      expect(harness.renderer.names, ['ليان']);
      expect(request.headers.containsKey('X-Kids-Session'), isFalse);
    },
  );

  test(
    'settings are a full PUT without PIN then re-read confirmed settings',
    () async {
      await harness.repository.login('012345');
      final before = harness.matching('GET', 'settings').length;
      await harness.repository.save(parentsSnapshot.settings);
      final request = harness.matching('PUT', 'settings').single;
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(body.keys.toSet(), {
        'name',
        'age',
        'language',
        'name_bitmap',
        'daily_minutes',
        'break_minutes',
        'bedtime_enabled',
        'bedtime_start',
        'bedtime_end',
        'sound_level',
      });
      expect(body.containsKey('pin'), isFalse);
      expect(body.containsKey('current_pin'), isFalse);
      expect(base64Decode(body['name_bitmap'] as String), hasLength(256));
      expect(request.headers['X-Kids-Session'], _token);
      expect(harness.matching('GET', 'settings'), hasLength(before + 1));
      expect(harness.devices.exclusiveCalls, 2);
    },
  );

  test(
    'wrong current PIN keeps original session; successful PIN change rotates token',
    () async {
      await harness.repository.login('012345');
      harness.routes['GET /v1/kids/auth'] = (_) =>
          _json({'ok': false, 'error': 'incorrect_pin'}, 401);
      await expectLater(
        harness.repository.changePin('000000', '654321'),
        failsWith('incorrect_pin'),
      );
      await harness.repository.refresh();
      expect(
        harness.matching('GET', 'settings').last.headers['X-Kids-Session'],
        _token,
      );
      harness.routes['GET /v1/kids/auth'] = (_) => _authenticated(_replacement);
      await harness.repository.changePin('012345', '654321');
      expect(
        harness.matching('POST', 'pin').last.headers['X-Kids-Session'],
        _token,
      );
      expect(
        harness.matching('GET', 'settings').last.headers['X-Kids-Session'],
        _replacement,
      );
    },
  );

  test(
    'server session expiry clears credentials and emits expiry once',
    () async {
      await harness.repository.login('012345');
      final events = <ParentsAccessEvent>[];
      final subscription = harness.repository.accessChanges.listen(events.add);
      addTearDown(subscription.cancel);
      harness.routes['GET /v1/kids/settings'] = (_) =>
          _json({'ok': false, 'error': 'parent_login_required'}, 401);
      await expectLater(
        harness.repository.refresh(),
        failsWith('parent_login_required'),
      );
      expect(events, [ParentsAccessEvent.expired]);
      final requests = harness.matching('GET', 'settings').length;
      await expectLater(
        harness.repository.refresh(),
        failsWith('parent_login_required'),
      );
      expect(harness.matching('GET', 'settings'), hasLength(requests));
    },
  );

  test(
    'local expiry rejects before the network and does not extend on settings reads',
    () async {
      final started = harness.clock;
      await harness.repository.login('012345');
      harness.clock = started.add(const Duration(seconds: 590));
      await harness.repository.refresh();
      final requests = harness.matching('GET', 'settings').length;
      harness.clock = started.add(const Duration(seconds: 600));
      await expectLater(
        harness.repository.refresh(),
        failsWith('parent_login_required'),
      );
      expect(harness.matching('GET', 'settings'), hasLength(requests));
    },
  );

  test(
    'changing robot identity invalidates credentials even at the same IP',
    () async {
      await harness.repository.login('012345');
      final events = <ParentsAccessEvent>[];
      final subscription = harness.repository.accessChanges.listen(events.add);
      addTearDown(subscription.cancel);
      harness.devices.update(
        const ParentsDevice(host: '192.168.1.23', identity: 'robot-B'),
      );
      expect(events, [ParentsAccessEvent.deviceChanged]);
      final requests = harness.matching('GET', 'settings').length;
      await expectLater(
        harness.repository.refresh(),
        failsWith('parent_login_required'),
      );
      expect(harness.matching('GET', 'settings'), hasLength(requests));
    },
  );

  test(
    'late login response after disposal cannot mint client access or poll',
    () async {
      final late = Completer<http.Response>();
      harness.routes['POST /v1/kids/login'] = (_) => late.future;
      final pending = harness.repository.login('012345');
      final assertion = expectLater(pending, failsWith('cancelled'));
      await Future<void>.delayed(Duration.zero);
      await harness.repository.dispose();
      late.complete(_pending());
      await assertion;
      expect(harness.matching('GET', 'auth'), isEmpty);
      expect(harness.matching('GET', 'settings'), isEmpty);
    },
  );

  test('offline logout clears client access and does not exit KIDS', () async {
    await harness.repository.login('012345');
    harness.routes['POST /v1/kids/logout'] = (_) =>
        throw http.ClientException('offline');
    await harness.repository.lock();
    expect(harness.matching('POST', 'logout'), hasLength(1));
    expect(harness.matching('POST', 'exit'), isEmpty);
    await expectLater(
      harness.repository.refresh(),
      failsWith('parent_login_required'),
    );
  });

  test(
    'mutation pending or failed readback cannot be reported as confirmed settings',
    () async {
      await harness.repository.login('012345');
      harness.routes['POST /v1/kids/enter'] = (_) =>
          _json({'ok': true, 'pending': true}, 202);
      await expectLater(
        harness.repository.setActive(true),
        failsWith('invalid_response'),
      );
      harness.routes.remove('POST /v1/kids/enter');
      harness.routes['GET /v1/kids/settings'] = (_) =>
          throw http.ClientException('readback offline');
      await expectLater(
        harness.repository.setActive(true),
        failsWith('network'),
      );
      expect(harness.matching('POST', 'enter'), hasLength(2));
    },
  );
}
