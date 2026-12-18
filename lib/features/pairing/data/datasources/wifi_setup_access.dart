import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:vimo/core/utils.dart';
import 'package:vimo/features/connection/data/datasources/local_network_access.dart';

/// Android uses the system's Wi-Fi picker, then routes this process over Wi-Fi
/// even though the setup AP has no Internet. iOS uses manual Settings > Wi-Fi.
class WifiSetupAccess {
  static const _channel = MethodChannel('nuno/wifi_setup');
  static bool get _android =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<bool> join() async {
    await LocalNetworkAccess.ensure(request: true);
    if (!_android) return false;
    try {
      return await _channel.invokeMethod<bool>('join') == true;
    } on MissingPluginException {
      throw const AppFailure(
        'أعد بناء التطبيق بعد تشغيل tool/install_wifi_bridge.dart؛ النسخة القديمة لا تدعم إعداد Wi-Fi.',
      );
    } on PlatformException catch (error) {
      if (error.code == 'wifi_disabled') {
        throw const AppFailure(
          'شغّل Wi-Fi من إعدادات الهاتف ثم جرّب اختيار شبكة فيمو.',
        );
      }
      if (error.code == 'location_disabled') {
        throw const AppFailure(
          'هذا إصدار أندرويد يحتاج تشغيل خدمة الموقع لعرض نافذة اختيار Wi-Fi. فعّلها ثم أعد المحاولة.',
        );
      }
      throw const AppFailure(
        'لم يتم الاتصال. اسمح بالأجهزة القريبة/الموقع عند طلبه، أو اختر VIMO-SETUP من إعدادات Wi-Fi ثم تابع يدوياً.',
      );
    }
  }

  /// Quiet lifecycle probe, never permission prompts or a system picker.
  static Future<bool> tryUseConnectedNetwork() async {
    if (!_android) return false;
    try {
      await LocalNetworkAccess.ensure(request: false);
      return await _channel.invokeMethod<bool>('useConnected') == true;
    } on AppFailure {
      return false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static Future<void> useConnectedNetwork() async {
    await LocalNetworkAccess.ensure(request: true);
    if (!_android) return;
    try {
      if (await _channel.invokeMethod<bool>('useConnected') != true) {
        throw const AppFailure(
          'وصّل الهاتف أولاً بشبكة VIMO-SETUP، ووافق على البقاء متصلاً بدون إنترنت.',
        );
      }
    } on MissingPluginException {
      throw const AppFailure(
        'شغّل tool/install_wifi_bridge.dart وأعد بناء تطبيق Android بالكامل.',
      );
    } on PlatformException {
      throw const AppFailure(
        'تعذّر استخدام شبكة Wi-Fi. افتح إعدادات الهاتف واختر شبكة فيمو.',
      );
    }
  }

  static Future<void> openSettings() async {
    if (!_android) {
      throw const AppFailure(
        'على iPhone: افتح الإعدادات ← Wi-Fi، واختر الشبكة المطلوبة ثم ارجع إلى فيمو.',
      );
    }
    try {
      await _channel.invokeMethod<void>('settings');
    } on MissingPluginException {
      throw const AppFailure(
        'دعم Wi-Fi غير مدمج في نسخة التطبيق المثبّتة. شغّل BUILD_ANDROID.cmd من مجلد المشروع المصحّح ثم ثبّت APK الجديد؛ الاتصال اليدوي بالشبكة وحده لا يصلح هذا الخطأ.',
      );
    } on PlatformException {
      throw const AppFailure('افتح إعدادات Wi-Fi من الهاتف مباشرة.');
    }
  }

  /// A diagnostic only: its absence must never be treated as successful setup.
  static Future<int?> bridgeVersion() async {
    if (!_android) return null;
    try {
      final value = await _channel.invokeMapMethod<String, dynamic>(
        'bridgeInfo',
      );
      return value?['version'] is int ? value!['version'] as int : null;
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  static Future<void> release() async {
    if (!_android) return;
    try {
      await _channel.invokeMethod<void>('release');
    } on MissingPluginException {
      /* Not bound by this app. */
    } on PlatformException {
      /* Network may already have disappeared. */
    }
  }
}
