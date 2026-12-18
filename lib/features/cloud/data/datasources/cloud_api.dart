import 'package:vimo/features/cloud/data/models/cloud_session.dart';
import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:vimo/core/storage/app_storage.dart';
import 'package:vimo/core/utils.dart';

class CloudApi {
  CloudApi(this.storage, {http.Client? client})
    : _client = client ?? http.Client();
  static const buildUrl = String.fromEnvironment(
    'VIMO_CLOUD_URL',
    defaultValue: String.fromEnvironment('NUNO_CLOUD_URL'),
  );
  static const buildPublicKey = String.fromEnvironment(
    'VIMO_CLOUD_PUBLIC_KEY',
    defaultValue: String.fromEnvironment('NUNO_CLOUD_PUBLIC_KEY'),
  );
  bool get preconfigured => buildUrl.isNotEmpty && buildPublicKey.isNotEmpty;
  final AppStorage storage;
  final http.Client _client;
  String url = '', publicKey = '';
  CloudSession? session;
  Future<void>? _refreshing;
  bool get configured => url.isNotEmpty && publicKey.isNotEmpty;
  bool get signedIn => session != null;

  Future<void> load() async {
    final cfg = await storage.readJson('cloud_config');
    if (cfg['url'] is String && cfg['key'] is String) {
      try {
        url = validateCloudUrl(cfg['url'] as String);
        validatePublicKey(cfg['key'] as String);
        publicKey = cfg['key'] as String;
      } catch (_) {
        url = '';
        publicKey = '';
      }
    }
    // A distributed app can include public backend configuration at build time.
    // configure() invalidates a session if the configured project changed.
    if (preconfigured) await configure(buildUrl, buildPublicKey);
    final saved = await storage.readSecret('session');
    if (configured && saved != null) {
      try {
        session = CloudSession.fromJson(asMap(jsonDecode(saved)));
      } catch (_) {
        await storage.deleteSecret('session');
      }
    }
  }

  Future<void> configure(String inputUrl, String key) async {
    final normalized = validateCloudUrl(inputUrl);
    validatePublicKey(key);
    if (url != normalized || publicKey != key.trim()) {
      session = null;
      await storage.deleteSecret('session');
    }
    url = normalized;
    publicKey = key.trim();
    await storage.writeJson('cloud_config', {'url': url, 'key': publicKey});
  }

  Future<dynamic> _request(
    String method,
    String path,
    Map<String, dynamic>? body, {
    bool authenticated = false,
    bool mayRefresh = true,
    String? expectedUserId,
    String? expectedProjectUrl,
    bool decodeApplicationErrors = true,
  }) async {
    if (!configured)
      throw const AppFailure(
        'أضف رابط Supabase والمفتاح العام من إعدادات الحساب.',
      );
    void checkAccount() {
      if (expectedUserId != null &&
          (session?.userId != expectedUserId || url != expectedProjectUrl)) {
        throw const AppFailure(
          'تغيّر الحساب أثناء الطلب. راجع الطلب من الحساب الذي بدأته منه.',
          409,
        );
      }
    }

    checkAccount();
    if (authenticated && mayRefresh) await _ensureSession();
    checkAccount();
    if (authenticated && session == null)
      throw const AppFailure('سجّل الدخول أولاً.');
    final request = http.Request(method, Uri.parse('$url$path'));
    request.followRedirects = false;
    request.headers.addAll({
      'apikey': publicKey,
      'Content-Type': 'application/json',
    });
    if (authenticated) {
      request.headers['Authorization'] = 'Bearer ${session!.accessToken}';
    } else if (publicKey.startsWith('eyJ')) {
      request.headers['Authorization'] = 'Bearer $publicKey';
    }
    if (body != null) request.body = jsonEncode(body);
    try {
      final response = await _client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 12));
      checkAccount();
      dynamic data;
      try {
        data = response.body.isEmpty
            ? <String, dynamic>{}
            : jsonDecode(response.body);
      } catch (_) {
        throw const AppFailure('رد السحابة غير مفهوم؛ تحقّق من رابط المشروع.');
      }
      if (response.statusCode == 401 && authenticated && mayRefresh) {
        await _refreshOnce();
        checkAccount();
        return await _request(
          method,
          path,
          body,
          authenticated: true,
          mayRefresh: false,
          expectedUserId: expectedUserId,
          expectedProjectUrl: expectedProjectUrl,
          decodeApplicationErrors: decodeApplicationErrors,
        );
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final map = asMap(data);
        final message =
            (map['msg'] ??
                    map['error_description'] ??
                    map['message'] ??
                    map['error'] ??
                    '')
                .toString();
        if (response.statusCode == 429)
          throw const AppFailure(
            'طلبات كثيرة. انتظر قليلاً قبل إعادة المحاولة.',
            429,
          );
        if (message.contains('Email not confirmed'))
          throw const AppFailure('فعّل بريدك الإلكتروني ثم سجّل الدخول.');
        if (message.contains('Invalid login credentials'))
          throw const AppFailure('البريد أو كلمة المرور غير صحيحة.');
        if (message.contains('PGRST202') || map['code'] == 'PGRST202') {
          if (expectedUserId != null) {
            throw const AppFailure('خدمة الطلبات غير متاحة حاليًا.', 503);
          }
          throw const AppFailure(
            'دوال قاعدة البيانات غير مثبتة. شغّل backend/supabase.sql ثم backend/v12_couple.sql في مشروعك.',
          );
        }
        throw AppFailure(
          'تعذّر طلب السحابة: ${message.isEmpty ? response.statusCode : message}',
          response.statusCode,
        );
      }
      final result = asMap(data);
      if (result['ok'] == false && decodeApplicationErrors) {
        final code = result['error']?.toString() ?? '';
        throw AppFailure(
          <String, String>{
                'CODE_NOT_FOUND': 'رمز الصديق غير موجود.',
                'SELF_REQUEST': 'هذا رمز حسابك أنت.',
                'RATE_LIMITED': 'وصلت إلى حد الطلبات. حاول لاحقاً.',
                'NOT_FRIENDS': 'يجب قبول الصداقة قبل إرسال الرسائل.',
                'ALREADY_PAIRED':
                    'أحد الحسابين لديه ربط أو طلب Couple قائم؛ ألغِه أولاً.',
                'NOT_PAIRED':
                    'ربط Couple غير فعّال. حدّث الحالة وتأكد من قبول الطرفين.',
                'ID_CONFLICT':
                    'تغيّر محتوى محاولة إرسال سابقة؛ ابدأ رسالة جديدة.',
                'BLOCKED': 'لا يمكن التواصل مع هذا الحساب.',
                'INVALID_INPUT': 'تحقّق من طول الرسالة والمدخلات.',
                'NOT_FOUND': 'العنصر لم يعد متاحاً.',
                'NOT_ALLOWED': 'لا تملك صلاحية تنفيذ هذا الإجراء.',
              }[code] ??
              'تعذّر إكمال العملية: $code',
        );
      }
      return data;
    } on TimeoutException {
      throw const AppFailure(
        'انتهت مهلة اتصال السحابة؛ لا يوجد تأكيد لتنفيذ الطلب.',
      );
    } on http.ClientException {
      throw const AppFailure(
        'لا يوجد اتصال بالسحابة. تحقّق من الإنترنت وإعدادات المشروع.',
      );
    }
  }

  Future<void> _saveSession(Map<String, dynamic> result) async {
    session = CloudSession.fromJson(result);
    await storage.writeSecret('session', jsonEncode(session!.toJson()));
  }

  Future<void> _ensureSession() async {
    if (session == null) throw const AppFailure('سجّل الدخول أولاً.');
    if (session!.expiresSoon) await _refreshOnce();
  }

  Future<void> _refreshOnce() {
    final pending = _refreshing;
    if (pending != null) return pending;
    final future = _refresh();
    _refreshing = future;
    return future.whenComplete(() => _refreshing = null);
  }

  Future<void> _refresh() async {
    final current = session;
    if (current == null)
      throw const AppFailure('انتهت الجلسة؛ سجّل الدخول مجدداً.');
    final currentProject = url, currentPublicKey = publicKey;
    bool ownsCurrentSession() =>
        session?.userId == current.userId &&
        session?.refreshToken == current.refreshToken &&
        url == currentProject &&
        publicKey == currentPublicKey;
    try {
      final result = asMap(
        await _request('POST', '/auth/v1/token?grant_type=refresh_token', {
          'refresh_token': current.refreshToken,
        }, mayRefresh: false),
      );
      if (!ownsCurrentSession())
        return; // Ignore refresh replies from a previous account/project.
      await _saveSession(result);
    } on AppFailure catch (e) {
      if ((e.code == 400 || e.code == 401) && ownsCurrentSession()) {
        session = null;
        await storage.deleteSecret('session');
      }
      rethrow;
    }
  }

  Future<void> signIn(String email, String password) async {
    final result = asMap(
      await _request('POST', '/auth/v1/token?grant_type=password', {
        'email': email.trim(),
        'password': password,
      }, mayRefresh: false),
    );
    await _saveSession(result);
  }

  Future<bool> signUp(String name, String email, String password) async {
    final result = asMap(
      await _request('POST', '/auth/v1/signup', {
        'email': email.trim(),
        'password': password,
        'data': {'display_name': name.trim()},
      }, mayRefresh: false),
    );
    if (result['access_token'] is String) {
      await _saveSession(result);
      return true;
    }
    return false;
  }

  Future<void> verifySignup(String email, String token) async {
    final result = asMap(
      await _request('POST', '/auth/v1/verify', {
        'email': email.trim(),
        'token': token.trim(),
        'type': 'email',
      }, mayRefresh: false),
    );
    await _saveSession(result);
  }

  Future<void> resendSignup(String email) async {
    await _request('POST', '/auth/v1/resend', {
      'email': email.trim(),
      'type': 'signup',
    }, mayRefresh: false);
  }

  Future<void> sendRecovery(String email) async {
    await _request('POST', '/auth/v1/recover', {
      'email': email.trim(),
    }, mayRefresh: false);
  }

  Future<void> recoverPassword(
    String email,
    String token,
    String password,
  ) async {
    final result = asMap(
      await _request('POST', '/auth/v1/verify', {
        'email': email.trim(),
        'token': token.trim(),
        'type': 'recovery',
      }, mayRefresh: false),
    );
    await _saveSession(result);
    await _request('PUT', '/auth/v1/user', {
      'password': password,
    }, authenticated: true);
  }

  Future<void> signOut() async {
    try {
      if (session != null)
        await _request(
          'POST',
          '/auth/v1/logout?scope=local',
          {},
          authenticated: true,
        );
    } finally {
      session = null;
      await storage.deleteSecret('session');
    }
  }

  Future<Map<String, dynamic>> rpc(
    String name, [
    Map<String, dynamic> args = const {},
  ]) async => asMap(
    await _request('POST', '/rest/v1/rpc/$name', args, authenticated: true),
  );

  /// A purchase request must never move to another account during refresh.
  /// Server idempotency handles an authenticated retry of the same request.
  Future<Map<String, dynamic>> rpcForUser(
    String name,
    Map<String, dynamic> arguments, {
    required String userId,
  }) async => asMap(
    await _request(
      'POST',
      '/rest/v1/rpc/$name',
      arguments,
      authenticated: true,
      expectedUserId: userId,
      expectedProjectUrl: url,
      decodeApplicationErrors: false,
    ),
  );
  Future<Map<String, dynamic>> dashboard() => rpc('nuno_dashboard_v2');
  Future<void> requestFriend(String code) async {
    await rpc('nuno_request_friend', {'p_code': code.trim().toUpperCase()});
  }

  Future<void> respondFriend(String id, bool accept) async {
    await rpc('nuno_respond_friend', {'p_id': id, 'p_accept': accept});
  }

  Future<void> blockFriend(String otherId) async {
    await rpc('nuno_block_friend', {'p_other': otherId});
  }

  Future<void> unblockFriend(String otherId) async {
    await rpc('nuno_unblock_friend', {'p_other': otherId});
  }

  Future<void> requestCouple(String other) async {
    await rpc('nuno_couple_request', {'p_other': other});
  }

  Future<void> respondCouple(String id, bool accept) async {
    await rpc('nuno_couple_respond', {'p_id': id, 'p_accept': accept});
  }

  Future<void> removeCouple() async {
    await rpc('nuno_couple_remove');
  }

  Future<void> sendMessage(
    String recipient,
    String text,
    String style,
    String clientId,
    List<String> frames, {
    bool couple = false,
  }) async {
    await rpc('nuno_send_message_v2', {
      'p_recipient': recipient,
      'p_body': text.trim(),
      'p_style': style,
      'p_client_id': clientId,
      'p_frames': frames,
      'p_couple': couple,
    });
  }

  Future<void> markRead(String id) async {
    await rpc('nuno_mark_read', {'p_id': id});
  }

  Future<Map<String, dynamic>> registerRobot(String name, String secret) =>
      rpc('nuno_register_robot', {'p_name': name, 'p_secret': secret});
  Future<void> removeRobot() async {
    await rpc('nuno_remove_robot');
  }

  Future<void> deleteAccount() async {
    await rpc('nuno_delete_account');
    session = null;
    await storage.deleteSecret('session');
  }

  void dispose() => _client.close();
}
