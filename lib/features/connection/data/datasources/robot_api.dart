import 'package:vimo/features/connection/data/models/robot_snapshot_model.dart';
import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:vimo/core/domain/entities/robot_models.dart';
import 'package:vimo/core/utils.dart';
import 'package:vimo/features/firmware/data/datasources/firmware_update.dart';
import 'package:vimo/core/rendering/oled_renderer.dart';

/// Retains the machine-readable device rejection without exposing credentials.
class RobotApiFailure extends AppFailure {
  const RobotApiFailure(String message, int status, this.deviceCode)
    : super(message, status);
  final String deviceCode;
}

class RobotApi implements OtaTransport {
  RobotApi({http.Client? client, http.Client Function()? otaClientFactory})
    : _client = client ?? http.Client(),
      _otaClientFactory = otaClientFactory ?? (() => http.Client());
  final http.Client Function() _otaClientFactory;
  final http.Client _client;
  Uri? _base;
  String _key = '';
  bool get configured => _base != null && _key.isNotEmpty;
  String get host => _base?.authority ?? '';
  void configure(String host, String key) {
    final uri = robotBaseUri(host);
    if (!RegExp(r'^[a-fA-F0-9]{32,64}$').hasMatch(key.trim())) {
      throw const AppFailure(
        'مفتاح الروبوت يجب أن يكون رمزاً سداسياً بطول 32 إلى 64 خانة.',
      );
    }
    _base = uri;
    _key = key.trim();
  }

  Future<void> openSetup() async {
    await _request('POST', '/v1/setup');
  }

  void clear() {
    _base = null;
    _key = '';
  }

  Future<Map<String, dynamic>> _request(
    String method,
    String path, [
    Map<String, dynamic>? body,
  ]) async {
    if (!configured)
      throw const AppFailure('اربط الروبوت أولاً من صفحة الاتصال.');
    final req = http.Request(method, _base!.replace(path: path));
    req.followRedirects = false;
    req.headers.addAll({
      'X-Device-Key': _key,
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    });
    if (body != null) req.body = jsonEncode(body);
    try {
      final response = await _client
          .send(req)
          .then(http.Response.fromStream)
          .timeout(Duration(seconds: path == "/v1/routines" ? 15 : 5));
      if (response.statusCode == 401) {
        throw const AppFailure(
          'مفتاح الروبوت غير صحيح. أعد ربطه عبر شبكة الإعداد ورمز الشاشة.',
          401,
        );
      }
      Map<String, dynamic> data;
      try {
        data = asMap(jsonDecode(response.body));
      } catch (_) {
        throw const AppFailure(
          'وصل رد غير متوافق من الجهاز. تحقّق من عنوانه والـ Firmware.',
        );
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final code = data['error'];
        final message =
            <String, String>{
              'use_secure_setup':
                  'غيّر الشبكة من إعداد Wi-Fi المشفّر، وليس من الواجهة القديمة.',
              'home_network_only':
                  'أكمل الإعداد وارجع لشبكة البيت قبل التحكم بالروبوت.',
              'setup_active': 'أكمل نافذة إعداد الشبكة أولاً.',
              'busy': 'هناك جلسة فعّالة. أوقفها قبل بدء جلسة أخرى.',
              'session_mismatch':
                  'تغيّرت الجلسة على الروبوت؛ حدّث الحالة قبل المحاولة.',
              'kids_parent_exit_required':
                  'البرنامج المثبّت على الروبوت يقيّد هذا الإجراء. راجع إعداداته من واجهة الروبوت المحلية.',
              'clock_required':
                  'ساعة الروبوت غير مضبوطة؛ أعد الاتصال لمزامنتها.',
              'display_unavailable':
                  'شاشة OLED غير مكتشفة. تحقّق من المتحكّم والأسلاك وعنوان I2C.',
              'invalid_input':
                  'إحدى القيم غير مقبولة لدى الروبوت. راجع المدخلات.',
              'storage_unavailable':
                  'ذاكرة إعدادات الروبوت غير متاحة. افحص Serial Monitor قبل إعادة المحاولة.',
              'storage_full':
                  'مساحة إعدادات الروبوت لا تكفي لحفظ الروتين. حدّث Firmware لإصلاح تخزين الصور المضغوطة، ولا تمسح إعدادات الشبكة.',
              'routine_storage_limit':
                  'صور الروتينات كبيرة جداً. قلّل طول أسماء المواعيد أو عددها، وحاول مجدداً.',
              'bad_transition':
                  'لا يمكن تنفيذ هذا الإجراء في حالة الجلسة الحالية.',
            }[code] ??
            'رفض الروبوت الطلب (${response.statusCode}).';
        throw RobotApiFailure(
          message,
          response.statusCode,
          code is String ? code : '',
        );
      }
      return data;
    } on TimeoutException {
      throw const AppFailure(
        'لم يصل تأكيد من الروبوت. قد يكون نفّذ الأمر؛ حدّث حالته قبل إعادة المحاولة.',
      );
    } on http.ClientException {
      throw const AppFailure(
        'تعذّر الوصول للروبوت. تأكّد أن الهاتف والجهاز على الشبكة نفسها.',
      );
    }
  }

  Future<RobotSnapshot> state() async =>
      RobotSnapshotMapper.fromJson(await _request('GET', '/v1/state'));
  Future<void> syncTime() async {
    final now = DateTime.now();
    await _request('POST', '/v1/time', {
      'epoch_ms': now.millisecondsSinceEpoch,
      'timezone_offset_minutes': now.timeZoneOffset.inMinutes,
    });
  }

  Future<void> saveProfile(RobotProfile p) async {
    await _request('PUT', '/v1/profile', {
      ...RobotProfileMapper.toJson(p),
      'request_id': newUuid(),
    });
  }

  Future<void> expression(String value) async {
    await _request('POST', '/v1/expression', {
      'expression': value,
      'request_id': newUuid(),
    });
  }

  Future<void> startFocus({
    required String requestId,
    required String title,
    required int focusMinutes,
    required int breakMinutes,
  }) async {
    await _request('POST', '/v1/focus', {
      'action': 'start',
      'request_id': requestId,
      'title': title,
      'focus_seconds': focusMinutes * 60,
      'break_seconds': breakMinutes * 60,
    });
  }

  Future<void> focusAction(String action, String sessionId) async {
    await _request('POST', '/v1/focus', {
      'action': action,
      'session_id': sessionId,
      'request_id': newUuid(),
    });
  }

  Future<void> saveRoutines(List<Routine> routines) async {
    await _request('PUT', '/v1/routines', {
      'routines': await Future.wait(
        routines.map(
          (r) async => {
            ...RoutineMapper.toJson(r),
            'bitmap': (await OledRenderer.textFrames(
              r.title,
              maxPages: 1,
            )).single,
          },
        ),
      ),
      'timezone_offset_minutes': DateTime.now().timeZoneOffset.inMinutes,
      'request_id': newUuid(),
    });
  }

  Future<void> setNetwork(String ssid, String password) async {
    throw const AppFailure('استخدم ربط فيمو عبر Wi-Fi لتغيير الشبكة بأمان.');
  }

  Future<void> setCloud({
    required String url,
    required String publicKey,
    required String deviceId,
    required String secret,
  }) async {
    await _request('PUT', '/v1/cloud', {
      'url': url,
      'public_key': publicKey,
      'device_id': deviceId,
      'secret': secret,
      'request_id': newUuid(),
    });
  }

  Future<void> clearCloud() async {
    await _request('DELETE', '/v1/cloud');
  }

  Future<void> sound(bool enabled, bool active) async {
    await _request('PUT', '/v1/sound', {
      'enabled': enabled,
      'active_buzzer': active,
    });
  }

  Future<void> testSound() async {
    await _request('POST', '/v1/sound/test', {});
  }

  Future<void> coupleTouch(bool enabled) async {
    await _request('PUT', '/v1/couple', {'touch_send': enabled});
  }

  Future<void> nudge() async {
    await _request('POST', '/v1/couple/nudge', {});
  }

  Future<void> localMessage(String text) async {
    final frames = await OledRenderer.textFrames(text, maxPages: 1);
    await _request('POST', '/v1/message', {
      'text': text,
      'bitmap': frames.single,
    });
  }

  Future<Map<String, dynamic>> _otaRequest(
    String method,
    String action, [
    Map<String, dynamic>? body,
  ]) async {
    if (!configured) throw const AppFailure('اربط فيمو على شبكة البيت أولاً.');
    final client = _otaClientFactory();
    final request =
        http.Request(method, _base!.replace(path: '/v1/ota/$action'))
          ..followRedirects = false
          ..headers.addAll({
            'X-Device-Key': _key,
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          });
    if (body != null) request.body = jsonEncode(body);
    try {
      return await (() async {
        final response = await client.send(request);
        final bytes = <int>[];
        await for (final part in response.stream) {
          if (bytes.length + part.length > 4096)
            throw const AppFailure('رد التحديث أكبر من المسموح.');
          bytes.addAll(part);
        }
        if (response.statusCode == 404)
          throw const AppFailure(
            'نسخة الروبوت الحالية لا تدعم OTA. ثبّت نسخة التفعيل مرة واحدة عبر USB أولاً.',
            404,
          );
        if (response.statusCode == 401)
          throw const AppFailure('مفتاح الروبوت غير صحيح. أعد الربط.', 401);
        Map<String, dynamic> data;
        try {
          data = asMap(jsonDecode(utf8.decode(bytes)));
        } catch (_) {
          throw const AppFailure('وصل رد غير صالح من واجهة تحديث الروبوت.');
        }
        if (response.statusCode != 200 || data['ok'] != true) {
          final message =
              <String, String>{
                'home_network_only':
                    'التحديث متاح عبر شبكة البيت فقط، وليس شبكة الإعداد المفتوحة.',
                'Origin not allowed': 'مصدر طلب التحديث غير مسموح.',
                'no_ota_partition':
                    'ذاكرة الروبوت غير مجهزة للتحديث. يلزم تفعيل OTA عبر USB مرة واحدة.',
                'signing_key_missing':
                    'مفتاح الناشر غير مثبت. أعد بناء نسخة التفعيل بالسكربت المرفق.',
                'key_mismatch':
                    'هذا الملف لا يخص مفتاح الناشر المعتمد على الروبوت.',
                'invalid_signature':
                    'رفض الروبوت توقيع الملف. لا تستخدم هذا الملف.',
                'bad_package': 'بيانات حزمة التحديث غير متوافقة.',
                'old_version': 'الملف بنفس الإصدار الحالي أو أقدم منه.',
                'ota_busy':
                    'هناك تحديث قيد التنفيذ. انتظر انتهاءه أو انتهاء مهلته.',
                'robot_busy':
                    'الروبوت مشغول. أنهِ الفوكس أو انتظر انتهاء الطلب الحالي ثم حاول مجدداً.',
                'upload_expired':
                    'انتهت مهلة الرفع. بقي البرنامج السابق؛ ابدأ المحاولة من جديد.',
                'upload_mismatch':
                    'جلسة الرفع لم تعد موجودة. افحص الإصدار ثم أعد المحاولة.',
                'upload_phase':
                    'مرحلة التحديث غير متوقعة؛ أعد فحص حالة الروبوت.',
                'invalid_chunk': 'بيانات جزء من الملف غير صالحة.',
                'offset_mismatch': 'ترتيب أجزاء الملف غير صحيح؛ أُوقف الرفع.',
                'chunk_mismatch': 'تغيّرت بيانات جزء معاد إرساله؛ أُلغي الرفع.',
                'image_incomplete': 'لم يستلم الروبوت الملف كاملاً.',
                'image_invalid':
                    'رفض فحص ESP32 صورة البرنامج. بقي الإصدار السابق.',
                'image_hash_mismatch':
                    'فشل فحص سلامة البرنامج على الروبوت. بقي الإصدار السابق.',
                'flash_begin_failed':
                    'تعذّر تجهيز مساحة التحديث. افحص التغذية وحالة ذاكرة الروبوت.',
                'flash_write_failed':
                    'فشلت الكتابة إلى الذاكرة. لا تفصل التغذية؛ أعد فحص حالة الروبوت.',
                'hash_failed': 'تعذّر فحص سلامة البيانات؛ لم يُعتمد التحديث.',
                'commit_failed': 'لم يتم اعتماد صورة البرنامج الجديدة للإقلاع.',
                'commit_in_progress':
                    'بدأ اعتماد التحديث وإعادة التشغيل؛ لا تفصل الكهرباء.',
              }[data['error']] ??
              'رفض الروبوت التحديث (${response.statusCode}).';
          throw AppFailure(message, response.statusCode);
        }
        return data;
      })().timeout(const Duration(seconds: 15));
    } on TimeoutException {
      throw const OtaNetworkFailure();
    } on http.ClientException {
      throw const OtaNetworkFailure();
    } finally {
      client.close();
    }
  }

  @override
  Future<OtaStatus> otaStatus() async =>
      OtaStatus.fromJson(await _otaRequest('GET', 'status'));
  @override
  Future<Map<String, dynamic>> otaCommand(
    String action,
    Map<String, dynamic> body,
  ) {
    if (!{'start', 'chunk', 'finish', 'commit', 'cancel'}.contains(action)) {
      throw ArgumentError('Unknown OTA action');
    }
    return _otaRequest('POST', action, body);
  }

  void dispose() => _client.close();
}
