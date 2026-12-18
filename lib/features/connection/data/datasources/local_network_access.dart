import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:vimo/core/utils.dart';

/// Native permission guard, not a transport substitute. Polling never prompts.
class LocalNetworkAccess {
  static const _channel = MethodChannel('nuno/local_network');
  static Future<void> ensure({required bool request}) async {
    if (kIsWeb)
      throw const AppFailure(
        'هذه النسخة مخصصة لـ Android وiOS، وليست لتشغيل الويب.',
      );
    if (defaultTargetPlatform != TargetPlatform.android) return;
    try {
      final allowed = await _channel.invokeMethod<bool>('ensure', {
        'request': request,
      });
      if (allowed != true) {
        throw const AppFailure(
          'امنح التطبيق إذن الشبكة المحلية من إعدادات الهاتف، ثم اضغط اتصال.',
        );
      }
    } on MissingPluginException {
      throw const AppFailure(
        'نسخة التطبيق المثبّتة تفتقد دعم Android للشبكة. شغّل BUILD_ANDROID.cmd من مجلد المشروع المصحّح وثبّت APK الجديد؛ Hot Reload والاتصال اليدوي وحدهما لا يكفيان.',
      );
    } on PlatformException {
      throw const AppFailure(
        'تعذّر طلب إذن الشبكة المحلية. راجع أذونات التطبيق ثم أعد الاتصال.',
      );
    }
  }
}
