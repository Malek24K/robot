import 'dart:async';
import 'package:http/http.dart' as http;

/// Espressif HTTP transport. Security 1 encrypts the payload separately.
/// The session cookie is mandatory across HTTP socket changes; never log it.
class ProvisioningHttp {
  ProvisioningHttp({http.Client Function()? clientFactory})
    : _factory = clientFactory ?? (() => http.Client());
  final http.Client Function() _factory;
  http.Client? _client;
  String _cookie = '';
  int _generation = 0;
  static final Uri base = Uri.parse('http://192.168.4.1:8080');

  void reset() {
    _generation++;
    _client?.close();
    _client = null;
    _cookie = '';
  }

  Future<List<int>> exchange(
    String endpoint,
    List<int> bytes, {
    Duration timeout = const Duration(seconds: 8),
  }) async {
    if (timeout <= Duration.zero)
      throw TimeoutException('Provisioning deadline');
    if (endpoint != 'prov-session' && endpoint != 'nuno-setup') {
      throw ArgumentError('Unknown provisioning endpoint');
    }
    if (bytes.isEmpty || bytes.length > 512) {
      throw const FormatException('Invalid provisioning packet size');
    }
    final generation = _generation;
    final client = _client ??= _factory();
    final request = http.Request('POST', base.replace(path: '/$endpoint'))
      ..followRedirects = false
      ..headers['Content-Type'] = 'application/octet-stream'
      ..headers['Accept'] = 'application/octet-stream'
      ..bodyBytes = bytes;
    if (_cookie.isNotEmpty) request.headers['Cookie'] = _cookie;
    // One total deadline, including reading the body (not a per-chunk timeout).
    return (() async {
      final response = await client.send(request);
      if (generation != _generation)
        throw const FormatException("Session closed");
      if (response.statusCode != 200) {
        throw const FormatException('Provisioning HTTP request rejected');
      }
      var nextCookie = _cookie;
      final cookie = response.headers['set-cookie'];
      if (cookie != null) {
        final match = RegExp(
          r'^session=([0-9]{1,10})(?:;|$)',
        ).firstMatch(cookie);
        if (match == null || int.parse(match.group(1)!) > 0xffffffff) {
          throw const FormatException('Invalid session cookie');
        }
        final next = 'session=${match.group(1)}';
        if (_cookie.isNotEmpty && _cookie != next) {
          throw const FormatException('Session changed; reauthenticate');
        }
        nextCookie = next;
      }
      final body = <int>[];
      await for (final chunk in response.stream) {
        body.addAll(chunk);
        if (body.length > 512)
          throw const FormatException('Oversized response');
      }
      if (generation != _generation || body.isEmpty) {
        throw const FormatException('Session closed');
      }
      _cookie = nextCookie;
      return body;
    })().timeout(
      timeout,
      onTimeout: () {
        if (generation == _generation) reset();
        throw TimeoutException('Provisioning timeout');
      },
    );
  }

  void dispose() => reset();
}
