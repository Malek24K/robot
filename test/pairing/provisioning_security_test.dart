import 'dart:convert';
import 'dart:io';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vimo/features/pairing/data/datasources/provisioning_security.dart';

List<int> hex(String value) => [
  for (var i = 0; i < value.length; i += 2)
    int.parse(value.substring(i, i + 2), radix: 16),
];
void main() {
  final installedFixture = File(
    'test/vimo_wifi_fix/pairing/fixtures/security1.json',
  );
  final fixtureFile = installedFixture.existsSync()
      ? installedFixture
      : File('test/pairing/fixtures/security1.json');
  final fixture =
      jsonDecode(fixtureFile.readAsStringSync()) as Map<String, dynamic>;
  test(
    'Security1 matches independent Python reference through both handshake rounds and data',
    () async {
      final security = ProvisioningSecurity();
      final key = await X25519().newKeyPairFromSeed(
        hex(fixture['client_seed'] as String),
      );
      var round = 0;
      await security.authenticate(fixture['pin'] as String, (request) async {
        expect(
          request,
          hex(fixture[round == 0 ? 'client_hello' : 'client_verify'] as String),
        );
        return hex(
          fixture[round++ == 0 ? 'server_hello' : 'server_verify'] as String,
        );
      }, testKeyPair: key);
      expect(round, 2);
      expect(
        security.encrypt(utf8.encode(fixture['request_plain'] as String)),
        hex(fixture['request_cipher'] as String),
      );
      expect(
        utf8.decode(
          security.decrypt(hex(fixture['response_cipher'] as String)),
        ),
        fixture['response_plain'],
      );
      security.dispose();
      expect(() => security.encrypt([1]), throwsStateError);
    },
  );
  test('wrong proof cannot authenticate or use the data cipher', () async {
    final security = ProvisioningSecurity();
    final key = await X25519().newKeyPairFromSeed(
      hex(fixture['client_seed'] as String),
    );
    var round = 0;
    await expectLater(
      security.authenticate(
        '87654321',
        (request) async => hex(
          fixture[round++ == 0 ? 'server_hello' : 'server_verify'] as String,
        ),
        testKeyPair: key,
      ),
      throwsA(anything),
    );
    expect(() => security.encrypt([1]), throwsStateError);
  });
  test('security downgrade and malformed protobuf are rejected', () async {
    final security = ProvisioningSecurity();
    await expectLater(
      security.authenticate('12345678', (_) async => [16, 0]),
      throwsFormatException,
    );
    expect(() => ProtoFields([10, 32, 0]), throwsFormatException);
    expect(() => ProtoFields([16, 1, 16, 1]), throwsFormatException);
    expect(() => ProtoFields(List.filled(513, 0)), throwsFormatException);
  });
  test('maximum base Wi-Fi payload fits the bounded firmware request', () {
    final data = utf8.encode(
      jsonEncode({
        'op': 'wifi',
        'ssid_b64': base64Encode(List.filled(32, 255)),
        'pass_b64': base64Encode(List.filled(63, 255)),
      }),
    );
    expect(data.length, lessThan(384));
  });
}
