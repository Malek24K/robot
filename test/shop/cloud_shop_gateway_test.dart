import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:vimo/core/utils.dart';
import 'package:vimo/features/cloud/data/datasources/cloud_api.dart';
import 'package:vimo/features/cloud/data/models/cloud_session.dart';
import 'package:vimo/features/session/domain/entities/app_session.dart';
import 'package:vimo/features/session/domain/repositories/app_repository.dart';
import 'package:vimo/features/shop/data/datasources/cloud_shop_gateway.dart';
import 'package:vimo/features/shop/data/models/shop_order_model.dart';
import 'package:vimo/features/shop/domain/entities/shop_models.dart';

import '../support/memory_storage.dart';

const _project = 'https://shop-test.supabase.co';
const _publicKey = 'sb_publishable_synthetic_test_key_1234567890';
const _requestId = '11111111-2222-4333-8444-555555555555';
const _rpcPath = '/rest/v1/rpc/create_shop_order_request';
const _parameters = <String, Object?>{
  'p_request_id': _requestId,
  'p_product_ids': ['vimo_robot', 'backpack', 'boots_black'],
  'p_customer': {
    'name': 'عميل تجريبي',
    'phone': '0000000000',
    'city': 'مدينة تجريبية',
    'note': '',
  },
};

http.Response _json(Object? value, [int status = 200]) => http.Response(
  jsonEncode(value),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);
Map<String, Object?> _ack([Map<String, Object?> parameters = _parameters]) => {
  'ok': true,
  'status': 'requested',
  'order_id': 'aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee',
  'reference': 'VIMO-123',
  'request_id': parameters['p_request_id'],
  'product_ids': parameters['p_product_ids'],
};
CloudSession _session({
  String user = 'user-A',
  String token = 'access-A',
  String refresh = 'refresh-A',
  bool expired = false,
}) => CloudSession(
  accessToken: token,
  refreshToken: refresh,
  expiresAt:
      DateTime.now().millisecondsSinceEpoch ~/ 1000 + (expired ? -1 : 3600),
  userId: user,
  email: '$user@invalid.test',
);
Map<String, Object?> _refreshed({String user = 'user-A'}) => {
  'access_token': 'access-refreshed',
  'refresh_token': 'refresh-refreshed',
  'expires_in': 3600,
  'user': {'id': user, 'email': '$user@invalid.test'},
};
Matcher _fails(String code) =>
    throwsA(isA<ShopFailure>().having((failure) => failure.code, 'code', code));

class _Sessions implements AppRepository {
  final events = StreamController<AppSession>.broadcast(sync: true);
  @override
  AppSession get current => AppSession(loading: false);
  @override
  Stream<AppSession> get sessions => events.stream;
  void publish() => events.add(current);
  @override
  Future<void> initialize() async {}
  @override
  void setForeground(bool value) {}
  @override
  void setProvisioning(bool value, {bool notify = true}) {}
  @override
  Future<void> dispose() => events.close();
}

class _TrackedClient extends http.BaseClient {
  _TrackedClient(Future<http.Response> Function(http.Request) handler)
    : delegate = MockClient(handler);
  final MockClient delegate;
  int closes = 0;
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      delegate.send(request);
  @override
  void close() {
    closes++;
    delegate.close();
  }
}

class _Harness {
  _Harness() {
    client = _TrackedClient((request) async {
      requests.add(request);
      return await (handler?.call(request) ?? _json(_ack()));
    });
    api = CloudApi(storage, client: client)
      ..url = _project
      ..publicKey = _publicKey
      ..session = _session();
    gateway = CloudShopGateway(
      api: api,
      sessions: sessions,
      publishAccount: () {
        publications++;
        sessions.publish();
      },
    );
  }
  final storage = MemoryStorage();
  final sessions = _Sessions();
  final requests = <http.Request>[];
  FutureOr<http.Response> Function(http.Request)? handler;
  late final CloudApi api;
  late final CloudShopGateway gateway;
  late final _TrackedClient client;
  int publications = 0;
  Future<void> close() async {
    await gateway.dispose();
    api.dispose();
    await sessions.dispose();
  }
}

void main() {
  late _Harness harness;
  setUp(() => harness = _Harness());
  tearDown(() => harness.close());

  test(
    'unconfigured and signed-out accounts cannot send a purchase request',
    () async {
      harness.api.url = '';
      await expectLater(
        harness.gateway.requestOrder(_parameters),
        _fails('store_unavailable'),
      );
      harness.api.url = _project;
      harness.api.session = null;
      await expectLater(
        harness.gateway.requestOrder(_parameters),
        _fails('sign_in_required'),
      );
      expect(harness.requests, isEmpty);
    },
  );

  test(
    'authenticated request uses the scoped RPC and retains raw application errors',
    () async {
      harness.handler = (_) =>
          _json({'ok': false, 'error': 'PRODUCT_UNAVAILABLE'});
      expect(await harness.gateway.requestOrder(_parameters), {
        'ok': false,
        'error': 'PRODUCT_UNAVAILABLE',
      });
      final request = harness.requests.single;
      expect(request.method, 'POST');
      expect(request.url.toString(), '$_project$_rpcPath');
      expect(request.headers['Authorization'], 'Bearer access-A');
      expect(request.headers['apikey'], _publicKey);
      expect(request.headers['Content-Type'], startsWith('application/json'));
      expect(request.headers.containsKey('X-Device-Key'), isFalse);
      expect(request.headers.containsKey('X-Kids-Session'), isFalse);
      expect(request.followRedirects, isFalse);
      expect(jsonDecode(request.body), _parameters);
      expect(harness.storage.values, isEmpty);
      expect(harness.publications, 1);
    },
  );

  test(
    'existing non-Shop cloud RPC still decodes its application error',
    () async {
      harness.handler = (_) => _json({'ok': false, 'error': 'NOT_FRIENDS'});
      await expectLater(
        harness.api.rpc('nuno_send_message_v2'),
        throwsA(
          isA<AppFailure>().having(
            (e) => e.message,
            'message',
            contains('الصداقة'),
          ),
        ),
      );
      expect(harness.requests, hasLength(1));
    },
  );

  test(
    'an expired session refreshes the same user before sending one order',
    () async {
      harness.api.session = _session(expired: true);
      harness.handler = (request) {
        if (request.url.path == '/auth/v1/token') {
          expect(request.url.queryParameters['grant_type'], 'refresh_token');
          expect(jsonDecode(request.body), {'refresh_token': 'refresh-A'});
          expect(request.headers.containsKey('Authorization'), isFalse);
          return _json(_refreshed());
        }
        expect(request.headers['Authorization'], 'Bearer access-refreshed');
        return _json(_ack());
      };
      expect(await harness.gateway.requestOrder(_parameters), _ack());
      expect(harness.requests.map((r) => r.url.path), [
        '/auth/v1/token',
        _rpcPath,
      ]);
      expect(harness.api.session?.userId, 'user-A');
      expect(harness.api.session?.accessToken, 'access-refreshed');
    },
  );

  test('401 refresh retry preserves the exact request body and UUID', () async {
    var orderCalls = 0;
    harness.handler = (request) {
      if (request.url.path == '/auth/v1/token') return _json(_refreshed());
      orderCalls++;
      return orderCalls == 1
          ? _json({'message': 'expired'}, 401)
          : _json(_ack());
    };
    expect(await harness.gateway.requestOrder(_parameters), _ack());
    expect(harness.requests.map((r) => r.url.path), [
      _rpcPath,
      '/auth/v1/token',
      _rpcPath,
    ]);
    final orders = harness.requests
        .where((r) => r.url.path == _rpcPath)
        .toList();
    expect(orders[0].body, orders[1].body);
    expect(jsonDecode(orders[1].body)['p_request_id'], _requestId);
    expect(orders[0].headers['Authorization'], 'Bearer access-A');
    expect(orders[1].headers['Authorization'], 'Bearer access-refreshed');
  });

  test(
    'a second401 does not start an unbounded refresh or purchase loop',
    () async {
      harness.handler = (request) => request.url.path == '/auth/v1/token'
          ? _json(_refreshed())
          : _json({'message': 'still unauthorized'}, 401);
      await expectLater(
        harness.gateway.requestOrder(_parameters),
        _fails('sign_in_required'),
      );
      expect(harness.requests.map((r) => r.url.path), [
        _rpcPath,
        '/auth/v1/token',
        _rpcPath,
      ]);
    },
  );

  test(
    'rpcForUser rejects a mismatched caller before network or refresh',
    () async {
      await expectLater(
        harness.api.rpcForUser(
          'create_shop_order_request',
          Map<String, dynamic>.from(_parameters),
          userId: 'user-B',
        ),
        throwsA(
          isA<AppFailure>().having((failure) => failure.code, 'status', 409),
        ),
      );
      expect(harness.requests, isEmpty);
    },
  );

  test(
    'account change during the order request rejects its old response',
    () async {
      final started = Completer<void>(), response = Completer<http.Response>();
      harness.handler = (_) {
        started.complete();
        return response.future;
      };
      final future = harness.gateway.requestOrder(_parameters);
      await started.future;
      harness.api.session = _session(
        user: 'user-B',
        token: 'access-B',
        refresh: 'refresh-B',
      );
      harness.sessions.publish();
      response.complete(_json(_ack()));
      await expectLater(future, _fails('account_changed'));
      expect(harness.api.session?.userId, 'user-B');
      expect(harness.requests, hasLength(1));
    },
  );

  test(
    'project change during the order request rejects its old response',
    () async {
      final started = Completer<void>(), response = Completer<http.Response>();
      harness.handler = (_) {
        started.complete();
        return response.future;
      };
      final future = harness.gateway.requestOrder(_parameters);
      await started.future;
      await harness.api.configure(
        'https://other-project.supabase.co',
        _publicKey,
      );
      response.complete(_json(_ack()));
      await expectLater(future, _fails('account_changed'));
      expect(harness.api.url, 'https://other-project.supabase.co');
      expect(harness.api.session, isNull);
      expect(harness.requests, hasLength(1));
    },
  );

  test(
    'account change during proactive refresh does not send under the new user',
    () async {
      final started = Completer<void>(), response = Completer<http.Response>();
      harness.api.session = _session(expired: true);
      harness.handler = (_) {
        started.complete();
        return response.future;
      };
      final future = harness.gateway.requestOrder(_parameters);
      await started.future;
      harness.api.session = _session(
        user: 'user-B',
        token: 'access-B',
        refresh: 'refresh-B',
      );
      response.complete(_json(_refreshed()));
      await expectLater(future, _fails('account_changed'));
      expect(harness.api.session?.userId, 'user-B');
      expect(harness.requests.single.url.path, '/auth/v1/token');
    },
  );

  test('stale refresh401 must not erase a newly signed-in account', () async {
    final started = Completer<void>(), response = Completer<http.Response>();
    harness.api.session = _session(expired: true);
    harness.handler = (_) {
      started.complete();
      return response.future;
    };
    final future = harness.gateway.requestOrder(_parameters);
    await started.future;
    final replacement = _session(
      user: 'user-B',
      token: 'access-B',
      refresh: 'refresh-B',
    );
    harness.api.session = replacement;
    await harness.storage.writeSecret(
      'session',
      jsonEncode(replacement.toJson()),
    );
    response.complete(_json({'message': 'old refresh revoked'}, 401));
    await expectLater(future, throwsA(isA<ShopFailure>()));
    expect(harness.api.session, same(replacement));
    expect(
      jsonDecode((await harness.storage.readSecret('session'))!)['user_id'],
      'user-B',
    );
    expect(harness.requests.single.url.path, '/auth/v1/token');
  });

  test(
    'refresh response from an old project cannot overwrite a replacement session even with token collision',
    () async {
      final started = Completer<void>(), response = Completer<http.Response>();
      harness.api.session = _session(expired: true);
      harness.handler = (_) {
        started.complete();
        return response.future;
      };
      final future = harness.gateway.requestOrder(_parameters);
      await started.future;
      await harness.api.configure(
        'https://other-project.supabase.co',
        _publicKey,
      );
      // Deliberately equal user/token values isolate the project boundary.
      final replacement = _session(
        token: 'new-project-access',
        refresh: 'refresh-A',
      );
      harness.api.session = replacement;
      response.complete(_json(_refreshed()));
      await expectLater(future, _fails('account_changed'));
      expect(harness.api.session, same(replacement));
      expect(harness.requests.single.url.host, 'shop-test.supabase.co');
    },
  );

  test('missing installed RPC is a store unavailable state', () async {
    harness.handler = (_) => _json({
      'code': 'PGRST202',
      'message': 'Function not found in schema cache',
    }, 404);
    await expectLater(
      harness.gateway.requestOrder(_parameters),
      _fails('store_unavailable'),
    );
    expect(harness.requests, hasLength(1));
  });

  test(
    'transport loss stays unconfirmed and never automatically resends an order',
    () async {
      harness.handler = (_) =>
          throw http.ClientException('simulated network loss');
      await expectLater(
        harness.gateway.requestOrder(_parameters),
        _fails('order_unconfirmed'),
      );
      expect(harness.requests, hasLength(1));
    },
  );

  test(
    'disposing the route leaves the shared API and account usable',
    () async {
      await harness.gateway.dispose();
      await expectLater(
        harness.gateway.requestOrder(_parameters),
        _fails('closed'),
      );
      expect(harness.requests, isEmpty);
      expect(harness.client.closes, 0);
      expect(harness.api.session?.userId, 'user-A');
      harness.handler = (_) => _json({'ok': true});
      expect(await harness.api.rpc('nuno_dashboard_v2'), {'ok': true});
      expect(harness.client.closes, 0);
      expect(
        harness.requests.single.url.path,
        '/rest/v1/rpc/nuno_dashboard_v2',
      );
    },
  );

  test(
    'account stream and lifecycle refresh work with no robot configured',
    () async {
      final values = <ShopAccount>[];
      final subscription = harness.gateway.accounts.listen(values.add);
      addTearDown(subscription.cancel);
      expect(harness.sessions.current.connected, isFalse);
      expect(harness.sessions.current.robotConfigured, isFalse);
      harness.api.session = null;
      await harness.gateway.refreshAccount();
      harness.sessions.publish();
      harness.api.session = _session();
      await harness.gateway.refreshAccount();
      expect(values, [
        const ShopAccount(configured: true, signedIn: false),
        const ShopAccount(configured: true, signedIn: true, userId: 'user-A'),
      ]);
      expect(harness.requests, isEmpty);
    },
  );

  test(
    'actual local Postgres receipts decode through the production HTTP gateway and receipt mapper',
    () async {
      // Exact synthetic receipts from validation/backend/receipt_fixtures.json,
      // generated by executing backend/shop_orders.sql in local PostgreSQL.
      // Inline copies keep the installed app test suite self-contained.
      const receipts = <Map<String, dynamic>>[
        {
          'ok': true,
          'status': 'requested',
          'order_id': 'ffcd9e29-678f-421c-81c4-781dd8cf47d6',
          'reference': 'VIMO-6',
          'request_id': '8506604e-f923-40d2-9646-4c1e0556c97a',
          'product_ids': ['vimo_robot'],
        },
        {
          'ok': true,
          'status': 'requested',
          'order_id': '60d14b10-14ec-4edc-8799-61be7362e43b',
          'reference': 'VIMO-8',
          'request_id': '02124bd7-ed7e-4de2-b132-bb92b511a980',
          'product_ids': ['backpack', 'headset', 'vimo_robot'],
        },
      ];
      for (final receipt in receipts) {
        final draft = ShopOrderDraft(
          requestId: receipt['request_id'] as String,
          productIds: (receipt['product_ids'] as List<String>).reversed,
          customer: const ShopCustomer(
            name: 'عميل تجريبي',
            phone: '0000000000',
            city: 'مدينة تجريبية',
          ),
        );
        harness.handler = (_) => _json(receipt);
        final reply = await harness.gateway.requestOrder(
          ShopOrderModel.payload(draft),
        );
        final decoded = ShopOrderModel.receipt(reply, draft);
        expect(decoded.orderId, receipt['order_id']);
        expect(decoded.reference, receipt['reference']);
        expect(decoded.status, 'requested');
      }
      expect(harness.requests, hasLength(2));
    },
  );
}
