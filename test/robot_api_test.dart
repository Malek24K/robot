// Test doubles are restricted to this test directory. Runtime uses real HTTP only.
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import '../lib/core/utils.dart';
import '../lib/services/robot_api.dart';

void main() {
  const key = '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';
  test('state request sends actual authentication header and parses identity', () async {
    final api = RobotApi(client: MockClient((request) async {
      expect(request.method, 'GET'); expect(request.url.path, '/v1/state');
      expect(request.headers['X-Device-Key'] ?? request.headers['x-device-key'], key);
      return http.Response(jsonEncode({'product': 'nuno', 'protocol_version': 1, 'hardware_id': 'test-hardware'}), 200);
    }));
    api.configure('192.168.4.1', key);
    expect((await api.state()).hardwareId, 'test-hardware'); api.dispose();
  });
  test('start carries stable request UUID and time values in seconds', () async {
    final api = RobotApi(client: MockClient((request) async {
      expect(request.url.path, '/v1/focus'); expect(request.method, 'POST');
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['action'], 'start'); expect(body['focus_seconds'], 1500);
      expect(body['break_seconds'], 300); expect(body['request_id'], 'kept-id');
      return http.Response('{"ok":true}', 200);
    }));
    api.configure('192.168.4.1', key);
    await api.startFocus(requestId: 'kept-id', title: 'Study', focusMinutes: 25, breakMinutes: 5);
    api.dispose();
  });
  test('unauthorized response is an error, not a simulated successful state', () async {
    final api = RobotApi(client: MockClient((_) async => http.Response('{"error":"unauthorized"}', 401)));
    api.configure('192.168.4.1', key);
    await expectLater(api.state(), throwsA(isA<AppFailure>())); api.dispose();
  });
  test('network client failure propagates as a user-facing failure', () async {
    final api = RobotApi(client: MockClient((_) async => throw http.ClientException('offline')));
    api.configure('192.168.4.1', key);
    await expectLater(api.state(), throwsA(isA<AppFailure>())); api.dispose();
  });
}
