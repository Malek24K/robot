import 'dart:async';
import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:http/http.dart' as http;
import 'package:nsd/nsd.dart' as nsd;
import 'package:vimo/core/utils.dart';

/// The advertised ID and address are only hints until the challenge succeeds.
class RobotDiscoveryCandidate {
  const RobotDiscoveryCandidate({
    required this.hardwareId,
    required this.host,
    this.port = 80,
  });

  final String hardwareId;
  final String host;
  final int port;
}

/// One search owns one browser. Kept injectable so timeout/cancellation tests
/// never need a real robot, multicast network, or platform channel.
abstract interface class RobotDiscoveryBrowser {
  Future<void> start();
  Iterable<RobotDiscoveryCandidate> get candidates;
  Future<void> stop();
}

class _NsdRobotBrowser implements RobotDiscoveryBrowser {
  nsd.Discovery? _discovery;
  bool _stopped = false;

  @override
  Future<void> start() async {
    final discovery = await nsd.startDiscovery(
      '_nuno._tcp',
      ipLookupType: nsd.IpLookupType.v4,
    );
    if (_stopped) {
      // A native start may finish after its caller's deadline or route close.
      // Do not retain an orphan multicast listener in that case.
      try {
        await nsd.stopDiscovery(discovery);
      } catch (_) {
        // The platform may already have disposed this discovery.
      }
      return;
    }
    _discovery = discovery;
  }

  @override
  Iterable<RobotDiscoveryCandidate> get candidates sync* {
    for (final service in _discovery?.services ?? <nsd.Service>[]) {
      final value = service.txt?['id'];
      if (value == null) continue;
      final id = utf8.decode(value, allowMalformed: true);
      for (final address in service.addresses ?? []) {
        yield RobotDiscoveryCandidate(
          hardwareId: id,
          host: address.address,
          port: service.port ?? 0,
        );
      }
    }
  }

  @override
  Future<void> stop() async {
    _stopped = true;
    final discovery = _discovery;
    _discovery = null;
    if (discovery != null) await nsd.stopDiscovery(discovery);
  }
}

/// Discovery never broadcasts a device key. Authenticate a fresh HMAC challenge
/// before sending any protected HTTP request to a new address advertised by mDNS.
class RobotDiscoveryClient {
  RobotDiscoveryClient({
    http.Client Function()? clientFactory,
    RobotDiscoveryBrowser Function()? browserFactory,
    this.verificationTimeout = const Duration(seconds: 3),
    this.discoveryTimeout = const Duration(seconds: 10),
    this.pollInterval = const Duration(milliseconds: 250),
    this.retryInterval = const Duration(seconds: 1),
  }) : _clientFactory = clientFactory ?? http.Client.new,
       _browserFactory = browserFactory ?? _NsdRobotBrowser.new;

  final http.Client Function() _clientFactory;
  final RobotDiscoveryBrowser Function() _browserFactory;
  final Duration verificationTimeout;
  final Duration discoveryTimeout;
  final Duration pollInterval;
  final Duration retryInterval;

  bool _identityValid(String id, String key) =>
      RegExp(r'^[a-f0-9]{1,16}$').hasMatch(id) &&
      RegExp(r'^[a-f0-9]{64}$').hasMatch(key);

  Future<bool> verify(
    String host,
    String id,
    String key, {
    bool Function()? cancelled,
    Duration? timeout,
  }) async {
    if (!_identityValid(id, key) || cancelled?.call() == true) return false;
    final client = _clientFactory();
    try {
      final base = robotBaseUri(host), nonce = secretHex();
      Future<bool> challenge() async {
        final request = http.Request('POST', base.replace(path: '/v1/discover'))
          ..followRedirects = false
          ..headers['Content-Type'] = 'application/json'
          ..body = jsonEncode({'nonce': nonce});
        final response = await client.send(request);
        if (response.statusCode != 200) return false;
        final bytes = <int>[];
        await for (final chunk in response.stream) {
          if (bytes.length + chunk.length > 512) return false;
          bytes.addAll(chunk);
        }
        final body = asMap(jsonDecode(utf8.decode(bytes)));
        if (body['hardware_id'] != id) return false;
        final mac = await Hmac.sha256().calculateMac(
          utf8.encode('nuno-discovery-v1\n$nonce\n$id'),
          secretKey: SecretKey(utf8.encode(key)),
        );
        final expected = mac.bytes
            .map((v) => v.toRadixString(16).padLeft(2, '0'))
            .join();
        final proof = body['proof'];
        if (proof is! String || proof.length != expected.length) return false;
        var difference = 0;
        for (var i = 0; i < expected.length; i++) {
          difference |= expected.codeUnitAt(i) ^ proof.codeUnitAt(i);
        }
        return difference == 0;
      }

      // This is a single deadline for headers, every body chunk, and HMAC.
      // A peer that drips bytes cannot extend the verification indefinitely.
      return await _bounded(
        challenge(),
        timeout ?? verificationTimeout,
        cancelled,
      );
    } catch (_) {
      return false;
    } finally {
      client.close();
    }
  }

  Future<String?> find(
    String id,
    String key, {
    bool Function()? cancelled,
  }) async {
    if (!_identityValid(id, key) || cancelled?.call() == true) return null;
    final elapsed = Stopwatch()..start();
    Duration remaining() => discoveryTimeout - elapsed.elapsed;
    final browser = _browserFactory();
    final attempts = <String, int>{};
    final retryAt = <String, Duration>{};
    try {
      await _bounded(browser.start(), remaining(), cancelled);
      while (remaining() > Duration.zero && cancelled?.call() != true) {
        final candidates = <String>{};
        for (final candidate in browser.candidates) {
          if (candidate.hardwareId != id || candidate.port != 80) continue;
          try {
            robotBaseUri(candidate.host);
            candidates.add(candidate.host);
          } catch (_) {
            // Private IPv4 only; public and malformed adverts are ignored.
          }
        }
        for (final host in candidates) {
          final budget = remaining();
          if (budget <= Duration.zero || cancelled?.call() == true) return null;
          if ((attempts[host] ?? 0) >= 2 ||
              elapsed.elapsed < (retryAt[host] ?? Duration.zero))
            continue;
          attempts[host] = (attempts[host] ?? 0) + 1;
          final valid = await verify(
            host,
            id,
            key,
            cancelled: cancelled,
            timeout: budget < verificationTimeout
                ? budget
                : verificationTimeout,
          );
          if (cancelled?.call() == true) return null;
          if (valid && remaining() > Duration.zero) return host;
          retryAt[host] = elapsed.elapsed + retryInterval;
        }
        final budget = remaining();
        if (budget <= Duration.zero) break;
        await _bounded(
          Future<void>.delayed(pollInterval < budget ? pollInterval : budget),
          budget,
          cancelled,
        );
      }
    } catch (_) {
      // Discovery is a bounded best-effort lookup. The caller keeps its saved
      // address and presents its existing reconnect/recovery message.
    } finally {
      final cleanup = browser.stop().catchError((Object _) {});
      final budget = remaining();
      if (budget > Duration.zero) {
        try {
          await cleanup.timeout(
            budget < const Duration(milliseconds: 250)
                ? budget
                : const Duration(milliseconds: 250),
          );
        } catch (_) {
          // Native cleanup must not hold the connection UI indefinitely.
        }
      } else {
        unawaited(cleanup);
      }
      elapsed.stop();
    }
    return null;
  }

  Future<T> _bounded<T>(
    Future<T> operation,
    Duration timeout,
    bool Function()? cancelled,
  ) {
    final result = Completer<T>();
    Timer? poll;
    final deadline = Timer(
      timeout > Duration.zero ? timeout : Duration.zero,
      () {
        if (!result.isCompleted)
          result.completeError(TimeoutException('Discovery deadline'));
      },
    );
    if (cancelled != null) {
      poll = Timer.periodic(const Duration(milliseconds: 25), (_) {
        if (!result.isCompleted && cancelled()) {
          result.completeError(const _DiscoveryCancelled());
        }
      });
    }
    operation.then(
      (value) {
        if (!result.isCompleted) result.complete(value);
      },
      onError: (Object error, StackTrace stack) {
        if (!result.isCompleted) result.completeError(error, stack);
      },
    );
    return result.future.whenComplete(() {
      deadline.cancel();
      poll?.cancel();
    });
  }
}

class _DiscoveryCancelled implements Exception {
  const _DiscoveryCancelled();
}

/// Compatibility facade for callers outside connection orchestration.
class RobotDiscovery {
  static final _client = RobotDiscoveryClient();

  static Future<bool> verify(String host, String id, String key) =>
      _client.verify(host, id, key);

  static Future<String?> find(
    String id,
    String key, {
    bool Function()? cancelled,
  }) => _client.find(id, key, cancelled: cancelled);
}
