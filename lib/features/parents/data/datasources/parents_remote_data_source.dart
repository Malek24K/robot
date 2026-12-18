import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:vimo/core/utils.dart';
import '../models/parents_models.dart';

class ParentsApiReply {
  const ParentsApiReply(this.statusCode, this.data);
  final int statusCode;
  final Map<String, dynamic> data;
}

/// One cancellable, bounded local HTTP operation. Never retries a mutation.
/// In particular, a lost PIN POST is not another allowed PIN attempt.
class ParentsRemoteDataSource {
  ParentsRemoteDataSource({http.Client Function()? clientFactory})
    : _clientFactory = clientFactory ?? http.Client.new;
  final http.Client Function() _clientFactory;
  final Map<http.Client, Completer<void>> _pending = {};
  int _generation = 0;
  bool _disposed = false;

  Future<ParentsApiReply> request(
    String host,
    String method,
    String path, {
    Map<String, Object>? body,
    String? token,
    String? requestId,
    Duration timeout = const Duration(seconds: 12),
  }) async {
    if (_disposed) throw parentsApiFailure('cancelled');
    final generation = _generation;
    final abort = Completer<void>(), client = _clientFactory();
    _pending[client] = abort;
    final uri = robotBaseUri(host).replace(
      path: path,
      queryParameters: requestId == null ? null : {'request_id': requestId},
    );
    final req = http.AbortableRequest(method, uri, abortTrigger: abort.future)
      ..followRedirects = false
      ..headers.addAll({
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        if (token != null) 'X-Kids-Session': token,
      });
    if (body != null) req.body = jsonEncode(body);
    try {
      return await Future.any<ParentsApiReply>([
        (() async {
          final response = await client.send(req);
          if (response.statusCode == 404 && path == '/v1/kids/status') {
            throw parentsApiFailure('unsupported');
          }
          if (response.statusCode >= 300 && response.statusCode < 400) {
            throw parentsApiFailure('invalid_response');
          }
          final bytes = <int>[];
          await for (final part in response.stream) {
            if (bytes.length + part.length > 16384)
              throw parentsApiFailure('invalid_response');
            bytes.addAll(part);
          }
          if (_disposed || generation != _generation)
            throw parentsApiFailure('cancelled');
          final dynamic decoded;
          try {
            decoded = jsonDecode(utf8.decode(bytes));
          } catch (_) {
            throw parentsApiFailure('invalid_response');
          }
          if (decoded is! Map<String, dynamic>)
            throw parentsApiFailure('invalid_response');
          if (response.statusCode < 200 ||
              response.statusCode >= 300 ||
              decoded['ok'] != true) {
            final retry = decoded['retry_after_seconds'];
            throw parentsApiFailure(
              decoded['error'] is String
                  ? decoded['error'] as String
                  : 'invalid_response',
              retryAfterSeconds: retry is int ? retry.clamp(0, 86400) : 0,
            );
          }
          return ParentsApiReply(response.statusCode, decoded);
        })().timeout(timeout),
        abort.future.then((_) => throw parentsApiFailure('cancelled')),
      ]);
    } on TimeoutException {
      throw parentsApiFailure('timeout');
    } on http.ClientException {
      throw parentsApiFailure(
        _disposed || generation != _generation ? 'cancelled' : 'network',
      );
    } finally {
      if (!abort.isCompleted) abort.complete();
      client.close();
      _pending.remove(client);
    }
  }

  void cancelPending() {
    _generation++;
    for (final entry in _pending.entries.toList()) {
      if (!entry.value.isCompleted) entry.value.complete();
      entry.key.close();
    }
    _pending.clear();
  }

  void dispose() {
    _disposed = true;
    cancelPending();
  }
}
