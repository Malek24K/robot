import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import '../lib/core/models.dart';
import '../lib/core/utils.dart';

void main() {
  test('private IPv4 destinations accepted; public HTTP destinations rejected', () {
    for (final host in ['192.168.4.1', 'http://10.0.0.20:8080', '172.16.0.5', '172.31.255.2']) {
      expect(robotBaseUri(host).scheme, 'http');
    }
    for (final host in ['8.8.8.8', 'localhost', '192.168.999.1', '172.32.0.1',
      'https://192.168.4.1', 'http://user@192.168.4.1', 'http://192.168.4.1/path', 'http://192.168.4.1?key=x']) {
      expect(() => robotBaseUri(host), throwsA(isA<AppFailure>()));
    }
  });
  test('cloud URL rejects non-Supabase and non-HTTPS destinations', () {
    expect(validateCloudUrl('https://test-project.supabase.co/'), 'https://test-project.supabase.co');
    for (final url in ['http://test.supabase.co', 'https://supabase.co.evil.com', 'https://test.supabase.co/rpc']) {
      expect(() => validateCloudUrl(url), throwsA(isA<AppFailure>()));
    }
  });
  test('only public project keys accepted', () {
    String token(String role) => 'eyJhbGciOiJIUzI1NiJ9.${base64Url.encode(utf8.encode(jsonEncode({'role': role}))).replaceAll('=', '')}.signature';
    expect(() => validatePublicKey(token('anon')), returnsNormally);
    expect(() => validatePublicKey('sb_publishable_abcdefghijklmnopqrstuvwxyz'), returnsNormally);
    expect(() => validatePublicKey(token('service_role')), throwsA(isA<AppFailure>()));
    expect(() => validatePublicKey('sb_secret_do_not_use_me'), throwsA(isA<AppFailure>()));
  });
  test('secure identifiers conform to protocol', () {
    final ids = List.generate(100, (_) => newUuid());
    expect(ids.toSet().length, 100);
    for (final id in ids) {
      expect(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$').hasMatch(id), isTrue);
    }
    expect(RegExp(r'^[0-9a-f]{64}$').hasMatch(secretHex()), isTrue);
  });
  test('routine roundtrip keeps Monday-based weekday mask', () {
    const r = Routine(id: 'id', title: 'استراحة', minute: 14 * 60 + 15, days: 1 | (1 << 6), action: 'break');
    final copy = Routine.fromJson(r.toJson());
    expect(copy.daysLabel, 'اثنين · أحد');
    expect(copy.timeLabel, '14:15');
    expect(copy.withEnabled(false).enabled, isFalse);
  });
  test('clock formatter and active-state handling', () {
    expect(clockText(-4), '00:00'); expect(clockText(1501), '25:01');
    expect(const FocusState(status: 'waiting_clock').active, isTrue);
    expect(const FocusState(status: 'completed').active, isFalse);
  });
  test('other firmware cannot report a false connected state', () {
    expect(() => RobotSnapshot.fromJson({'product': 'other', 'protocol_version': 1}), throwsA(isA<AppFailure>()));
    expect(() => RobotSnapshot.fromJson({'product': 'nuno', 'protocol_version': 2, 'hardware_id': '123'}), throwsA(isA<AppFailure>()));
    final state = RobotSnapshot.fromJson({'product': 'nuno', 'protocol_version': 1, 'hardware_id': '123'});
    expect(state.displayReady, isFalse); expect(state.clockReady, isFalse);
    expect(state.cloudReady, isFalse); expect(state.focus.completedTotal, 0);
  });
}
