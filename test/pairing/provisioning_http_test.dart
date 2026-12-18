import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:vimo/features/pairing/data/datasources/provisioning_http.dart';

void main() {
  test(
    'cookie is carried to the encrypted endpoint; no API key or redirects',
    () async {
      var round = 0;
      final wire = ProvisioningHttp(
        clientFactory: () => MockClient((request) async {
          expect(request.url.host, '192.168.4.1');
          expect(request.url.port, 8080);
          expect(request.followRedirects, false);
          expect(request.headers['X-Device-Key'], isNull);
          expect(request.headers['Content-Type'], 'application/octet-stream');
          if (round++ == 0) {
            expect(request.url.path, '/prov-session');
            expect(request.headers['Cookie'], isNull);
            return http.Response.bytes(
              [16, 1],
              200,
              headers: {'set-cookie': 'session=123456'},
            );
          }
          expect(request.url.path, '/nuno-setup');
          expect(request.headers['Cookie'], 'session=123456');
          return http.Response.bytes([1, 2, 3], 200);
        }),
      );
      expect(await wire.exchange('prov-session', [1]), [16, 1]);
      expect(await wire.exchange('nuno-setup', [2]), [1, 2, 3]);
      wire.dispose();
    },
  );
  test('changed cookie requires a new handshake', () async {
    var round = 0;
    final wire = ProvisioningHttp(
      clientFactory: () => MockClient(
        (_) async => http.Response.bytes(
          [1],
          200,
          headers: {'set-cookie': 'session=${++round}'},
        ),
      ),
    );
    await wire.exchange('prov-session', [1]);
    await expectLater(
      wire.exchange('prov-session', [2]),
      throwsFormatException,
    );
    wire.dispose();
  });
  test(
    'malformed cookie, redirect and oversized response fail closed',
    () async {
      for (final response in [
        http.Response.bytes(
          [1],
          200,
          headers: {'set-cookie': 'session=4294967296'},
        ),
        http.Response.bytes([1], 200, headers: {'set-cookie': 'unexpected=1'}),
        http.Response('', 302, headers: {'location': 'http://example.com'}),
        http.Response.bytes(List.filled(513, 0), 200),
      ]) {
        final wire = ProvisioningHttp(
          clientFactory: () => MockClient((_) async => response),
        );
        await expectLater(
          wire.exchange('prov-session', [1]),
          throwsFormatException,
        );
        wire.dispose();
      }
    },
  );
  test('reset drops the cookie before another security handshake', () async {
    var clientCount = 0;
    final wire = ProvisioningHttp(
      clientFactory: () {
        clientCount++;
        return MockClient((request) async {
          expect(request.headers['Cookie'], isNull);
          return http.Response.bytes(
            [1],
            200,
            headers: {'set-cookie': 'session=9'},
          );
        });
      },
    );
    await wire.exchange('prov-session', [1]);
    wire.reset();
    await wire.exchange('prov-session', [1]);
    expect(clientCount, 2);
    wire.dispose();
  });
  test('Wi-Fi request including idempotency ID fits firmware input buffer', () {
    final request = utf8.encode(
      jsonEncode({
        'op': 'wifi',
        'request_id': '00000000-0000-4000-8000-000000000001',
        'ssid_b64': base64Encode(List.filled(32, 255)),
        'pass_b64': base64Encode(List.filled(63, 255)),
      }),
    );
    expect(request.length, lessThan(384));
  });
  test('arbitrary endpoints are never used', () async {
    final wire = ProvisioningHttp();
    await expectLater(wire.exchange('v1/network', [1]), throwsArgumentError);
    wire.dispose();
  });
}
