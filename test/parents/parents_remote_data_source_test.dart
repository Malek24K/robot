import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:vimo/features/parents/data/datasources/parents_remote_data_source.dart';
import 'package:vimo/features/parents/data/models/parents_models.dart';
import 'package:vimo/features/parents/domain/entities/parents_models.dart';

import 'parents_test_support.dart';

http.Response _reply(Map<String, Object?> body, [int status = 200]) =>
    http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

class _TrackedClient extends http.BaseClient {
  _TrackedClient(this.handler, {this.onClose});
  final Future<http.StreamedResponse> Function(http.BaseRequest) handler;
  final void Function()? onClose;
  bool closed = false;
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      handler(request);
  @override
  void close() {
    closed = true;
    onClose?.call();
  }
}

void main() {
  test(
    'PIN stays in JSON body; parent token stays in header and redirects are disabled',
    () async {
      final requests = <http.Request>[];
      final source = ParentsRemoteDataSource(
        clientFactory: () => MockClient((request) async {
          requests.add(request);
          return _reply({'ok': true});
        }),
      );
      addTearDown(source.dispose);
      await source.request(
        '192.168.1.23',
        'POST',
        '/v1/kids/login',
        body: {'pin': '012345'},
      );
      await source.request(
        '192.168.1.23',
        'GET',
        '/v1/kids/settings',
        token: 'a' * 32,
      );
      expect(requests.first.method, 'POST');
      expect(
        requests.first.url.toString(),
        'http://192.168.1.23/v1/kids/login',
      );
      expect(jsonDecode(requests.first.body), {'pin': '012345'});
      expect(requests.first.headers.containsKey('X-Kids-Session'), isFalse);
      expect(requests.last.headers['X-Kids-Session'], 'a' * 32);
      expect(requests.last.url.query, isEmpty);
      expect(
        requests.every((request) => request.followRedirects == false),
        isTrue,
      );
    },
  );

  test(
    '404 status from old firmware is unsupported even when body is HTML',
    () async {
      final source = ParentsRemoteDataSource(
        clientFactory: () => MockClient(
          (_) async => http.Response('<html>Not found</html>', 404),
        ),
      );
      addTearDown(source.dispose);
      await expectLater(
        source.request('192.168.1.23', 'GET', '/v1/kids/status'),
        failsWith('unsupported'),
      );
    },
  );

  test(
    '202 pending is preserved as pending and not synthesized into settings',
    () async {
      final source = ParentsRemoteDataSource(
        clientFactory: () => MockClient((request) async {
          expect(request.url.queryParameters, {'request_id': 'b' * 32});
          return _reply({'ok': true, 'pending': true}, 202);
        }),
      );
      addTearDown(source.dispose);
      final response = await source.request(
        '192.168.1.23',
        'GET',
        '/v1/kids/auth',
        requestId: 'b' * 32,
      );
      expect(response.statusCode, 202);
      expect(response.data['pending'], isTrue);
      expect(response.data.containsKey('token'), isFalse);
    },
  );

  test('wrong PIN and expired session remain distinct server errors', () async {
    for (final code in ['incorrect_pin', 'parent_login_required']) {
      final source = ParentsRemoteDataSource(
        clientFactory: () =>
            MockClient((_) async => _reply({'ok': false, 'error': code}, 401)),
      );
      addTearDown(source.dispose);
      await expectLater(
        source.request(
          '192.168.1.23',
          'POST',
          '/v1/kids/login',
          body: {'pin': '012345'},
        ),
        failsWith(code),
      );
    }
  });

  test(
    'cooldown preserves numeric server wait and does not expose submitted PIN',
    () async {
      final source = ParentsRemoteDataSource(
        clientFactory: () => MockClient(
          (_) async => _reply({
            'ok': false,
            'error': 'try_later',
            'retry_after_seconds': 300,
          }, 429),
        ),
      );
      addTearDown(source.dispose);
      try {
        await source.request(
          '192.168.1.23',
          'POST',
          '/v1/kids/login',
          body: {'pin': '012345'},
        );
        fail('Expected cooldown');
      } on ParentsFailure catch (error) {
        expect(error.code, 'try_later');
        expect(error.retryAfterSeconds, 300);
        expect(error.message, contains('300'));
        expect(error.message, isNot(contains('012345')));
      }
    },
  );

  test(
    'redirects, success without ok, malformed JSON, and oversized responses fail closed',
    () async {
      for (final response in [
        _reply({'ok': true}, 302),
        _reply({'pending': false}),
        http.Response('not json', 200),
        http.Response('[]', 200),
        _reply({'ok': true, 'blob': 'x' * 17000}),
      ]) {
        final source = ParentsRemoteDataSource(
          clientFactory: () => MockClient((_) async => response),
        );
        addTearDown(source.dispose);
        await expectLater(
          source.request('192.168.1.23', 'GET', '/v1/kids/status'),
          failsWith('invalid_response'),
        );
      }
    },
  );

  test(
    'deadline includes response body and closes the client without resending',
    () async {
      final body = StreamController<List<int>>();
      var sends = 0;
      final client = _TrackedClient(
        (_) async {
          sends++;
          return http.StreamedResponse(body.stream, 200);
        },
        onClose: () {
          body.close();
        },
      );
      final source = ParentsRemoteDataSource(clientFactory: () => client);
      addTearDown(source.dispose);
      await expectLater(
        source.request(
          '192.168.1.23',
          'POST',
          '/v1/kids/login',
          body: {'pin': '012345'},
          timeout: const Duration(milliseconds: 15),
        ),
        failsWith('timeout'),
      );
      expect(sends, 1);
      expect(client.closed, isTrue);
    },
  );

  test(
    'late response after cancellation cannot produce successful data',
    () async {
      final ready = Completer<http.StreamedResponse>();
      final client = _TrackedClient((_) => ready.future);
      final source = ParentsRemoteDataSource(clientFactory: () => client);
      addTearDown(source.dispose);
      final request = source.request(
        '192.168.1.23',
        'GET',
        '/v1/kids/settings',
        token: 'a' * 32,
      );
      final assertion = expectLater(request, failsWith('cancelled'));
      source.cancelPending();
      ready.complete(
        http.StreamedResponse(
          Stream.value(utf8.encode(jsonEncode(settingsReply()))),
          200,
        ),
      );
      await assertion;
      expect(client.closed, isTrue);
    },
  );

  test(
    'firmware settings decoder preserves fields and rejects invalid typed values',
    () {
      expect(ParentsMapper.snapshot(settingsReply()), parentsSnapshot);
      expect(ParentsMapper.snapshot(settingsReply()).progress.badgeCount, 2);
      final invalidAge = settingsReply();
      (invalidAge['settings'] as Map<String, Object>)['age'] = '7';
      expect(
        () => ParentsMapper.snapshot(invalidAge),
        failsWith('invalid_response'),
      );
      final invalidBreak = settingsReply();
      (invalidBreak['settings'] as Map<String, Object>)['break_minutes'] = 29;
      expect(
        () => ParentsMapper.snapshot(invalidBreak),
        failsWith('invalid_response'),
      );
      final missing = settingsReply()..remove('progress');
      expect(
        () => ParentsMapper.snapshot(missing),
        failsWith('invalid_response'),
      );
    },
  );
}
