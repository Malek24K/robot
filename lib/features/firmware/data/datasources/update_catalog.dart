import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';
import 'package:http/http.dart' as http;
import 'package:vimo/core/utils.dart';
import 'package:vimo/features/firmware/data/models/firmware_package.dart';
import 'package:vimo/features/firmware/data/models/update_listing_model.dart';
export 'package:vimo/features/firmware/data/models/update_listing_model.dart';

/// Set when BUILDING THE APP, not on the ESP32:
/// --dart-define=VIMO_UPDATE_FEED_URL=https://your-domain/updates/latest.json
/// If empty, offline/manual .vimo OTA remains available.
const vimoUpdateFeedUrl = String.fromEnvironment('VIMO_UPDATE_FEED_URL');

Uri? configuredUpdateFeed() {
  if (vimoUpdateFeedUrl.trim().isEmpty) return null;
  return validateFeedUri(vimoUpdateFeedUrl);
}

Uri validateFeedUri(String raw) {
  final uri = Uri.tryParse(raw.trim());
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      uri.hasPort ||
      uri.hasQuery ||
      uri.hasFragment ||
      !uri.path.endsWith('/latest.json') ||
      uri.pathSegments.any((s) => s == '.' || s == '..')) {
    throw const AppFailure(
      'رابط نشر التحديثات غير صالح. استخدم HTTPS ينتهي بـ /latest.json.',
    );
  }
  return uri;
}

class UpdateCatalogService {
  UpdateCatalogService({http.Client? client})
    : _client = client ?? http.Client();
  final http.Client _client;
  bool _closed = false;
  void close() {
    _closed = true;
    _client.close();
  }

  Future<Uint8List> _read(
    Uri url,
    int maxBytes,
    Duration deadline, {
    void Function(int)? onBytes,
    bool Function()? cancelled,
  }) async {
    final stop = cancelled ?? () => false;
    Future<Uint8List> fetch() async {
      if (_closed || stop()) throw const AppFailure('تم إلغاء التنزيل.');
      final request = http.Request('GET', url)
        ..followRedirects = false
        ..headers['Cache-Control'] = 'no-cache';
      final response = await _client
          .send(request)
          .timeout(const Duration(seconds: 12));
      // Deliberately reject redirects, including HTTPS to HTTP downgrades.
      if (response.statusCode != 200) {
        throw AppFailure(
          'الخادم أعاد الحالة ${response.statusCode}. تحقق من نشر ملف التحديث.',
        );
      }
      final advertised = response.contentLength;
      if (advertised != null && advertised > maxBytes) {
        throw const AppFailure('حجم التحميل يتجاوز الحد الآمن.');
      }
      final builder = BytesBuilder(copy: false);
      await for (final chunk in response.stream.timeout(
        const Duration(seconds: 30),
      )) {
        if (_closed || stop()) throw const AppFailure('تم إلغاء التنزيل.');
        if (builder.length + chunk.length > maxBytes)
          throw const AppFailure('ملف التحديث أكبر من المساحة المسموحة.');
        builder.add(chunk);
        onBytes?.call(builder.length);
      }
      if (_closed || stop()) throw const AppFailure('تم إلغاء التنزيل.');
      return builder.takeBytes();
    }

    try {
      return await fetch().timeout(deadline);
    } on TimeoutException {
      close();
      throw const AppFailure(
        'انتهت مهلة تنزيل التحديث. تحقق من اتصال الإنترنت.',
      );
    } on AppFailure {
      rethrow;
    } catch (_) {
      throw const AppFailure(
        'تعذّر الاتصال بخادم التحديثات. تأكد من الإنترنت وحاول مجدداً.',
      );
    }
  }

  Future<UpdateListing> check(Uri indexUrl) async {
    validateFeedUri(indexUrl.toString());
    final bytes = await _read(indexUrl, 8192, const Duration(seconds: 25));
    try {
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map<String, dynamic>) throw const FormatException();
      return UpdateListing.parse(decoded, indexUrl);
    } on AppFailure {
      rethrow;
    } catch (_) {
      throw const AppFailure('ردّ خادم التحديثات ليس JSON صالحاً.');
    }
  }

  Future<FirmwarePackage> download(
    UpdateListing listing, {
    void Function(int, int)? onProgress,
    bool Function()? cancelled,
  }) async {
    final bytes = await _read(
      listing.downloadUri,
      listing.fileSize,
      const Duration(minutes: 3),
      cancelled: cancelled,
      onBytes: (count) => onProgress?.call(count, listing.fileSize),
    );
    if (bytes.length != listing.fileSize)
      throw const AppFailure('ملف التحديث نزل ناقصاً. حاول مجدداً.');
    final sha = (await Sha256().hash(
      bytes,
    )).bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
    if (sha != listing.fileSha256)
      throw const AppFailure(
        'بصمة ملف التحديث المحمّل لا تطابق النسخة المنشورة.',
      );
    final parsed = await FirmwarePackage.parse(bytes);
    if (parsed.version != listing.version || parsed.keyId != listing.keyId) {
      throw const AppFailure(
        'بيانات ملف التحديث تختلف عن الفهرس؛ تم إيقاف العملية.',
      );
    }
    return parsed;
  }
}
