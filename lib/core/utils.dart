import 'dart:convert';
import 'dart:math';

class AppFailure implements Exception {
  const AppFailure(this.message, [this.code]);
  final String message;
  final int? code;
  @override
  String toString() => message;
}

String errorText(Object e) => e is AppFailure
    ? e.message
    : 'تعذّر إكمال العملية. تحقّق من الاتصال والإعدادات ثم حاول مجدداً.';

String secretHex([int bytes = 32]) {
  final random = Random.secure();
  return List.generate(
    bytes,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}

String newUuid() {
  final random = Random.secure();
  final b = List.generate(16, (_) => random.nextInt(256));
  b[6] = (b[6] & 15) | 64;
  b[8] = (b[8] & 63) | 128;
  final h = b.map((v) => v.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-'
      '${h.substring(16, 20)}-${h.substring(20)}';
}

Map<String, dynamic> asMap(dynamic value) =>
    value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};
List<Map<String, dynamic>> mapList(dynamic value) => value is List
    ? value.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
    : <Map<String, dynamic>>[];
int asInt(dynamic value, [int fallback = 0]) =>
    value is num ? value.toInt() : fallback;
String clockText(int seconds) {
  final n = max(0, seconds);
  return '${(n ~/ 60).toString().padLeft(2, '0')}:'
      '${(n % 60).toString().padLeft(2, '0')}';
}

/// Only private IPv4 addresses are accepted for unencrypted device HTTP.
/// Cloud credentials can never be posted to an arbitrary public HTTP server.
Uri robotBaseUri(String input) {
  final raw = input.trim();
  final uri = Uri.tryParse(raw.contains('://') ? raw : 'http://$raw');
  if (uri == null ||
      uri.scheme != 'http' ||
      uri.userInfo.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment ||
      (uri.path.isNotEmpty && uri.path != '/')) {
    throw const AppFailure('أدخل عنوان IP محلياً فقط، مثل 192.168.4.1.');
  }
  final p = uri.host.split('.').map(int.tryParse).toList();
  final valid =
      p.length == 4 && p.every((v) => v != null && v >= 0 && v <= 255);
  final local =
      valid &&
      (p[0] == 10 ||
          (p[0] == 192 && p[1] == 168) ||
          (p[0] == 172 && p[1]! >= 16 && p[1]! <= 31));
  if (!local) {
    throw const AppFailure('التحكّم المباشر مسموح بعناوين الشبكة المحلية فقط.');
  }
  return uri.replace(path: '');
}

String validateCloudUrl(String value) {
  final uri = Uri.tryParse(value.trim());
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.userInfo.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment ||
      uri.hasPort ||
      !RegExp(r'^[a-z0-9-]+\.supabase\.co$').hasMatch(uri.host) ||
      (uri.path.isNotEmpty && uri.path != '/')) {
    throw const AppFailure(
      'أدخل رابط مشروع Supabase بصيغة https://PROJECT.supabase.co.',
    );
  }
  return 'https://${uri.host}';
}

void validatePublicKey(String key) {
  final k = key.trim();
  if (k.startsWith('sb_publishable_') && k.length > 25) return;
  if (k.startsWith('eyJ')) {
    try {
      final parts = k.split('.');
      if (parts.length == 3) {
        final payload = asMap(
          jsonDecode(
            utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
          ),
        );
        if (payload['role'] == 'anon') return;
      }
    } catch (_) {
      /* Reject malformed or non-public keys below. */
    }
  }
  throw const AppFailure(
    'استخدم Publishable key أو anon key فقط؛ لا تستخدم service_role أو secret key.',
  );
}
