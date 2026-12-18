import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:vimo/features/connection/data/datasources/robot_discovery.dart';

const _id = 'aabbcc123456';
final _key = 'c' * 64;

Future<String> _response(
  String nonce, {
  String id = _id,
  bool valid = true,
}) async {
  final mac = await Hmac.sha256().calculateMac(
    utf8.encode('nuno-discovery-v1\n$nonce\n$id'),
    secretKey: SecretKey(utf8.encode(_key)),
  );
  final proof = valid
      ? mac.bytes.map((v) => v.toRadixString(16).padLeft(2, '0')).join()
      : '0' * 64;
  return jsonEncode({'hardware_id': id, 'proof': proof});
}

/// Production still validates a private LAN address. This transport adapter
/// sends the exact generated HTTP challenge to a real loopback fixture server.
class _LoopbackClient extends http.BaseClient {
  _LoopbackClient(this.port);
  final int port;
  final inner = http.Client();
  bool closed = false;
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    final forwarded =
        http.Request(
            request.method,
            request.url.replace(host: '127.0.0.1', port: port),
          )
          ..followRedirects = request.followRedirects
          ..headers.addAll(request.headers)
          ..bodyBytes = (request as http.Request).bodyBytes;
    return inner.send(forwarded);
  }

  @override
  void close() {
    closed = true;
    inner.close();
  }
}

class _Browser implements RobotDiscoveryBrowser {
  List<RobotDiscoveryCandidate> items = [];
  Future<void>? startResult, stopResult;
  int starts = 0, stops = 0;
  @override
  Future<void> start() async {
    starts++;
    await startResult;
  }

  @override
  Iterable<RobotDiscoveryCandidate> get candidates => items;
  @override
  Future<void> stop() async {
    stops++;
    await stopResult;
  }
}

void main() {
  test(
    'real HTTP discovery verifies the firmware HMAC without sending the key',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final seen = <Map<String, Object?>>[];
      server.listen((request) async {
        final body =
            jsonDecode(await utf8.decoder.bind(request).join())
                as Map<String, dynamic>;
        seen.add({
          'path': request.uri.path,
          'method': request.method,
          'key': request.headers.value('X-Device-Key'),
          'body': body,
        });
        request.response.write(await _response(body['nonce'] as String));
        await request.response.close();
      });
      late _LoopbackClient transport;
      final discovery = RobotDiscoveryClient(
        clientFactory: () => transport = _LoopbackClient(server.port),
      );
      expect(await discovery.verify('192.168.1.60', _id, _key), isTrue);
      expect(seen.single['path'], '/v1/discover');
      expect(seen.single['method'], 'POST');
      expect(seen.single['key'], isNull);
      final body = seen.single['body']! as Map<String, dynamic>;
      expect(body.keys, ['nonce']);
      expect(body['nonce'], matches(RegExp(r'^[a-f0-9]{64}$')));
      expect(jsonEncode(seen), isNot(contains(_key)));
      expect(transport.closed, isTrue);
    },
  );

  test('real HTTP rejects mismatched identity and forged proof', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    var wrongIdentity = true;
    server.listen((request) async {
      final body =
          jsonDecode(await utf8.decoder.bind(request).join())
              as Map<String, dynamic>;
      request.response.write(
        await _response(
          body['nonce'] as String,
          id: wrongIdentity ? 'deadbeef' : _id,
          valid: wrongIdentity,
        ),
      );
      await request.response.close();
    });
    final discovery = RobotDiscoveryClient(
      clientFactory: () => _LoopbackClient(server.port),
    );
    expect(await discovery.verify('192.168.1.60', _id, _key), isFalse);
    wrongIdentity = false;
    expect(await discovery.verify('192.168.1.60', _id, _key), isFalse);
  });

  test(
    'one deadline bounds a real HTTP response that keeps dripping bytes',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final handlers = <Future<void>>[];
      server.listen((request) {
        final handled = () async {
          try {
            await request.drain<void>();
            for (var i = 0; i < 40; i++) {
              request.response.write(' ');
              await request.response.flush();
              await Future<void>.delayed(const Duration(milliseconds: 10));
            }
            await request.response.close();
          } catch (_) {
            /* Expected socket close at the verification deadline. */
          }
        }();
        handlers.add(handled);
      });
      final discovery = RobotDiscoveryClient(
        clientFactory: () => _LoopbackClient(server.port),
        verificationTimeout: const Duration(milliseconds: 70),
      );
      final elapsed = Stopwatch()..start();
      expect(await discovery.verify('192.168.1.60', _id, _key), isFalse);
      expect(elapsed.elapsed, lessThan(const Duration(milliseconds: 500)));
      await Future.wait(handlers);
    },
  );

  test(
    'invalid identity and public addresses never reach the network',
    () async {
      var sends = 0;
      final discovery = RobotDiscoveryClient(
        clientFactory: () => MockClient((_) async {
          sends++;
          return http.Response('{}', 200);
        }),
      );
      expect(await discovery.verify('192.168.1.60', '', ''), isFalse);
      expect(await discovery.verify('8.8.8.8', _id, _key), isFalse);
      expect(sends, 0);
    },
  );

  test(
    'mDNS start and stop cannot keep search beyond its total deadline',
    () async {
      final browser = _Browser()
        ..startResult = Completer<void>().future
        ..stopResult = Completer<void>().future;
      final discovery = RobotDiscoveryClient(
        browserFactory: () => browser,
        discoveryTimeout: const Duration(milliseconds: 60),
      );
      final elapsed = Stopwatch()..start();
      expect(await discovery.find(_id, _key), isNull);
      expect(elapsed.elapsed, lessThan(const Duration(milliseconds: 400)));
      expect(browser.starts, 1);
      expect(browser.stops, 1);
    },
  );

  test('cancellation interrupts an unfinished native start', () async {
    final browser = _Browser()..startResult = Completer<void>().future;
    var cancelled = false;
    final discovery = RobotDiscoveryClient(browserFactory: () => browser);
    final timer = Timer(
      const Duration(milliseconds: 10),
      () => cancelled = true,
    );
    addTearDown(timer.cancel);
    final elapsed = Stopwatch()..start();
    expect(await discovery.find(_id, _key, cancelled: () => cancelled), isNull);
    expect(elapsed.elapsed, lessThan(const Duration(milliseconds: 300)));
    expect(browser.stops, 1);
  });

  test(
    'transient challenge failure is retried within the shared search budget',
    () async {
      final browser = _Browser()
        ..items = const [
          RobotDiscoveryCandidate(hardwareId: _id, host: '192.168.1.60'),
          RobotDiscoveryCandidate(hardwareId: 'wrong', host: '192.168.1.61'),
          RobotDiscoveryCandidate(
            hardwareId: _id,
            host: '192.168.1.62',
            port: 81,
          ),
        ];
      var attempts = 0;
      final discovery = RobotDiscoveryClient(
        browserFactory: () => browser,
        clientFactory: () => MockClient((request) async {
          attempts++;
          expect(request.url.host, '192.168.1.60');
          if (attempts == 1) return http.Response('', 503);
          return http.Response(
            await _response(
              (jsonDecode(request.body) as Map)['nonce'] as String,
            ),
            200,
          );
        }),
        discoveryTimeout: const Duration(milliseconds: 500),
        pollInterval: const Duration(milliseconds: 5),
        retryInterval: const Duration(milliseconds: 10),
      );
      expect(await discovery.find(_id, _key), '192.168.1.60');
      expect(attempts, 2);
      expect(browser.stops, 1);
    },
  );
}
