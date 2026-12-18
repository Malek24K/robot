import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:vimo/features/pairing/data/datasources/provisioning_http.dart';
import 'package:vimo/features/pairing/data/datasources/provisioning_security.dart';
import 'package:vimo/features/pairing/data/datasources/softap_setup.dart';
import 'package:vimo/features/pairing/data/datasources/wifi_network_scanner.dart';
import 'package:vimo/features/pairing/domain/entities/setup_models.dart';

/// These tests exercise the production join state machine using the exact JSON
/// replies of uploaded firmware3/WifiSetup.h. A transparent cipher double makes
/// packet ordering inspectable; independent Security1 fixtures test the real
/// X25519/AES-CTR implementation separately. This does not simulate radio RF.
class _PacketSecurity extends ProvisioningSecurity {
  int handshakes = 0;
  bool ready = false;
  @override
  Future<void> authenticate(
    String pin,
    Future<List<int>> Function(List<int>) exchange, {
    SimpleKeyPair? testKeyPair,
  }) async {
    handshakes++;
    ready = true;
  }

  @override
  Uint8List encrypt(List<int> bytes) {
    if (!ready) throw StateError('Security1 session was reset');
    return Uint8List.fromList(bytes);
  }

  @override
  Uint8List decrypt(List<int> bytes) => encrypt(bytes);
  @override
  void dispose() {
    ready = false;
  }
}

class _Scan extends WifiNetworkScanner {
  _Scan() : super(rpc: (_) async => {});
  @override
  Future<List<SetupNetwork>> scan({
    bool Function()? cancelled,
    void Function(int attempt)? onAttempt,
  }) async => [const SetupNetwork('New home', -40, false)];
}

class _FirmwareReplies extends ProvisioningHttp {
  String attemptId = '';
  bool dropAck = false, wifiFailed = false, dropFirstFinish = false;
  bool dropBeforeAccept = false, wrongRequestId = false, storageFailed = false;
  int pendingStatuses = 0;
  int outageAfterWifi = 0, failedPackets = 0, finishCalls = 0, resets = 0;
  final writes = <Map<String, dynamic>>[];
  final operations = <String>[];
  @override
  void reset() {
    resets++;
  }

  @override
  Future<List<int>> exchange(
    String endpoint,
    List<int> bytes, {
    Duration timeout = const Duration(seconds: 8),
  }) async {
    final request = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
    final op = request['op'] as String;
    operations.add(op);
    if (outageAfterWifi > 0 && attemptId.isNotEmpty && op != 'wifi') {
      outageAfterWifi--;
      failedPackets++;
      throw const FormatException(
        'AP route temporarily unavailable during STA association',
      );
    }
    Map<String, dynamic> reply;
    if (op == 'info') {
      reply = {
        'ok': true,
        'protocol': 1,
        'transport': 'softap',
        'security': 1,
        'firmware': '1.6.0',
        'hardware_id': 'aabbcc',
        'name': 'VIMO-AABBCC',
        'api_key': 'a' * 64,
        'ip': '',
      };
    } else if (op == 'wifi') {
      writes.add(request);
      if (dropBeforeAccept) {
        dropBeforeAccept = false;
        throw const FormatException('write never reached firmware');
      }
      attemptId = request['request_id'] as String;
      if (dropAck) {
        dropAck = false;
        throw const FormatException('Radio changed before ACK');
      }
      reply = {'ok': true};
    } else if (op == 'status') {
      reply = {
        'ok': true,
        'state': wifiFailed
            ? 'wifi_failed'
            : storageFailed
            ? 'storage_failed'
            : pendingStatuses > 0
            ? 'connecting'
            : 'connected',
        'request_id': wrongRequestId ? 'another-attempt' : attemptId,
        'connected': !wifiFailed && !storageFailed && pendingStatuses == 0,
        'ip': wifiFailed ? '' : '192.168.10.20',
      };
      if (pendingStatuses > 0) pendingStatuses--;
    } else if (op == 'finish') {
      finishCalls++;
      if (dropFirstFinish) {
        dropFirstFinish = false;
        throw const FormatException('Lost finish session');
      }
      reply = {'ok': true};
    } else {
      throw StateError('Unexpected protocol op $op');
    }
    return utf8.encode(jsonEncode(reply));
  }
}

Future<SoftApSetup> _setup(
  _FirmwareReplies wire,
  _PacketSecurity security, {
  Future<bool> Function()? rebind,
  Future<void> Function(Duration)? delay,
}) async {
  final setup = SoftApSetup(
    wire: wire,
    security: security,
    scanner: _Scan(),
    tryUseConnectedNetwork: rebind ?? () async => true,
    releaseNetwork: () async {},
    delay: delay ?? (_) async {},
  );
  await setup.authenticate('12345678');
  expect(setup.phase, 'network');
  expect(setup.error, isEmpty);
  return setup;
}

class _StalledStatusClient extends http.BaseClient {
  final body = StreamController<List<int>>();
  bool closed = false;
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final json =
        jsonDecode(utf8.decode((request as http.Request).bodyBytes))
            as Map<String, dynamic>;
    if (json['op'] == 'status') return http.StreamedResponse(body.stream, 200);
    final reply = json['op'] == 'info'
        ? {
            'ok': true,
            'protocol': 1,
            'transport': 'softap',
            'security': 1,
            'hardware_id': 'aabbcc',
            'api_key': 'a' * 64,
            'ip': '',
          }
        : {'ok': true};
    return http.StreamedResponse(
      Stream.value(utf8.encode(jsonEncode(reply))),
      200,
    );
  }

  @override
  void close() {
    closed = true;
    unawaited(body.close());
  }
}

void main() {
  test(
    'accepted Wi-Fi with lost ACK and temporary AP gap resumes the same request',
    () async {
      final wire = _FirmwareReplies()
        ..dropAck = true
        ..outageAfterWifi = 5;
      final security = _PacketSecurity();
      var rebinds = 0;
      final setup = await _setup(
        wire,
        security,
        rebind: () async {
          rebinds++;
          return true;
        },
      );
      addTearDown(setup.dispose);
      final paired = await setup.join('New home', 'correct-password');
      expect(paired?.host, '192.168.10.20');
      expect(wire.writes, hasLength(1));
      expect(wire.failedPackets, 5);
      expect(rebinds, greaterThan(0));
      expect(security.handshakes, greaterThan(1));
      expect(setup.error, isEmpty);
    },
  );

  test(
    'temporary status gap after acknowledged Wi-Fi does not abort committed network',
    () async {
      final wire = _FirmwareReplies()..outageAfterWifi = 4;
      final security = _PacketSecurity();
      final setup = await _setup(wire, security);
      addTearDown(setup.dispose);
      final paired = await setup.join('New home', 'correct-password');
      expect(paired?.id, 'aabbcc');
      expect(wire.writes, hasLength(1));
      expect(setup.error, isEmpty);
    },
  );

  test(
    'finish reauthenticates after a lost session so the AP teardown is requested',
    () async {
      final wire = _FirmwareReplies();
      final security = _PacketSecurity();
      final setup = await _setup(wire, security);
      addTearDown(setup.dispose);
      expect(await setup.join('New home', 'correct-password'), isNotNull);
      wire.dropFirstFinish = true;
      final before = security.handshakes;
      await setup.finish();
      expect(wire.finishCalls, 2);
      expect(security.handshakes, greaterThan(before));
    },
  );

  test(
    'wrong credentials retain failure and never report old home as success',
    () async {
      final wire = _FirmwareReplies()..wifiFailed = true;
      final setup = await _setup(wire, _PacketSecurity());
      addTearDown(setup.dispose);
      expect(await setup.join('New home', 'wrong-password'), isNull);
      expect(setup.error, contains('فشل الاتصال'));
      expect(wire.writes, hasLength(1));
    },
  );

  test('closing during AP recovery cannot resume a credential write', () async {
    final wire = _FirmwareReplies()
      ..dropAck = true
      ..outageAfterWifi = 4;
    late SoftApSetup setup;
    var closed = false;
    setup = await _setup(
      wire,
      _PacketSecurity(),
      delay: (_) async {
        if (!closed && wire.attemptId.isNotEmpty) {
          closed = true;
          await setup.close();
        }
      },
    );
    addTearDown(setup.dispose);
    expect(await setup.join('New home', 'correct-password'), isNull);
    expect(wire.writes, hasLength(1));
    expect(setup.busy, isFalse);
  });
  test(
    'a write is resent only after authenticated status proves a different request ID',
    () async {
      final wire = _FirmwareReplies()..dropBeforeAccept = true;
      final setup = await _setup(wire, _PacketSecurity());
      addTearDown(setup.dispose);
      expect(await setup.join('New home', 'correct-password'), isNotNull);
      expect(wire.writes, hasLength(2));
      expect(wire.writes[0]['request_id'], wire.writes[1]['request_id']);
      expect(
        wire.operations,
        containsAllInOrder(['wifi', 'info', 'status', 'wifi', 'status']),
      );
    },
  );

  test(
    'late connection is polled without issuing another credential write',
    () async {
      final wire = _FirmwareReplies()..pendingStatuses = 5;
      final setup = await _setup(wire, _PacketSecurity());
      addTearDown(setup.dispose);
      expect(await setup.join('New home', 'correct-password'), isNotNull);
      expect(wire.writes, hasLength(1));
      expect(wire.operations.where((op) => op == 'status').length, 6);
    },
  );

  test(
    'connected reply for a different acknowledged attempt is never success',
    () async {
      final wire = _FirmwareReplies()..wrongRequestId = true;
      final setup = await _setup(wire, _PacketSecurity());
      addTearDown(setup.dispose);
      expect(await setup.join('New home', 'correct-password'), isNull);
      expect(setup.error, contains('لم يؤكد الروبوت'));
      expect(wire.writes, hasLength(1));
    },
  );

  test(
    'storage rollback is not mistaken for a successful network switch',
    () async {
      final wire = _FirmwareReplies()..storageFailed = true;
      final setup = await _setup(wire, _PacketSecurity());
      addTearDown(setup.dispose);
      expect(await setup.join('New home', 'correct-password'), isNull);
      expect(setup.error, contains('تعذّر حفظ الشبكة'));
    },
  );

  test(
    'one join deadline closes the live HTTP client during a stalled response body',
    () async {
      final client = _StalledStatusClient();
      final setup = SoftApSetup(
        wire: ProvisioningHttp(clientFactory: () => client),
        security: _PacketSecurity(),
        scanner: _Scan(),
        releaseNetwork: () async {},
        tryUseConnectedNetwork: () async => true,
        delay: (_) => Future<void>.delayed(const Duration(milliseconds: 1)),
        joinTimeout: const Duration(milliseconds: 60),
      );
      addTearDown(setup.dispose);
      await setup.authenticate('12345678');
      final elapsed = Stopwatch()..start();
      expect(await setup.join('New home', 'correct-password'), isNull);
      expect(client.closed, isTrue);
      expect(setup.busy, isFalse);
      expect(setup.error, contains('مهلة'));
      expect(elapsed.elapsed, lessThan(const Duration(milliseconds: 500)));
    },
  );
}
