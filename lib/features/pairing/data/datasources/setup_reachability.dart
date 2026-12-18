import 'dart:async';
import 'dart:io';
import 'package:vimo/core/utils.dart';
import 'package:vimo/features/pairing/data/datasources/provisioning_http.dart';

/// Checks only the TCP endpoint. No PIN, password or device key is sent.
/// An open port is NOT authentication: Security 1 is still required afterwards.
class SetupReachability {
  static Future<void> _probe() async {
    final socket = await Socket.connect(
      ProvisioningHttp.base.host,
      ProvisioningHttp.base.port,
      timeout: const Duration(seconds: 4),
    );
    socket.destroy();
  }

  static Future<void> ensure({Future<void> Function()? probe}) async {
    try {
      await (probe ?? _probe)();
    } on SocketException {
      throw const AppFailure(
        'تعذّر الوصول إلى خدمة إعداد فيمو على 192.168.4.1:8080. '
        'تأكد أن شبكة VIMO-SETUP ما زالت مفتوحة وأنك وافقت على البقاء بدون إنترنت. '
        'للتشخيص، أوقف بيانات الهاتف وVPN مؤقتاً، ثم أعد المحاولة.',
      );
    } on TimeoutException {
      throw const AppFailure(
        'لم ترد خدمة إعداد فيمو خلال المهلة. '
        'أعد فتح وضع الإعداد على الروبوت، واتصل بشبكته، ثم اضغط «أنا متصل — تابع».',
      );
    }
  }
}
