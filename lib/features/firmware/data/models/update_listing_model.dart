import 'package:vimo/core/utils.dart';
import 'package:vimo/features/firmware/data/models/firmware_package.dart';

import 'package:vimo/features/firmware/data/models/ota_models.dart';

/// Public *discovery* metadata, NOT a substitute for the signed .vimo package.
/// The ESP32 verifies the actual release signature before touching flash.
class UpdateListing {
  UpdateListing._(
    this.version,
    this.file,
    this.fileSize,
    this.fileSha256,
    this.keyId,
    this.notes,
    this.downloadUri,
  );
  final String version, file, fileSha256, keyId, notes;
  final int fileSize;
  final Uri downloadUri;

  factory UpdateListing.parse(Map<String, dynamic> map, Uri indexUrl) {
    const fields = {
      'schema',
      'product',
      'board',
      'layout',
      'version',
      'key_id',
      'file',
      'file_size',
      'file_sha256',
      'notes',
    };
    if (map.keys.toSet().difference(fields).isNotEmpty ||
        !fields.every(map.containsKey) ||
        map['schema'] != 1 ||
        map['product'] != 'VIMO' ||
        map['board'] != otaBoard ||
        map['layout'] != otaLayout ||
        map['version'] is! String ||
        map['file'] is! String ||
        map['key_id'] is! String ||
        map['file_sha256'] is! String ||
        map['file_size'] is! int ||
        map['notes'] is! String) {
      throw const AppFailure('فهرس التحديثات غير متوافق مع فيمو.');
    }
    final version = map['version'] as String;
    firmwareVersionCode(version);
    final file = map['file'] as String;
    final key = map['key_id'] as String;
    final digest = map['file_sha256'] as String;
    final bytes = map['file_size'] as int;
    final notes = map['notes'] as String;
    if (file != 'VIMO-$version-ESP32C3.vimo' ||
        !RegExp(r'^[a-f0-9]{16}$').hasMatch(key) ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(digest) ||
        bytes < 1036 ||
        bytes > otaMaxImageBytes + 2060 ||
        notes.length > 400) {
      throw const AppFailure('فهرس التحديثات يحتوي ملفاً أو بصمة غير صالحة.');
    }
    final downloadUri = indexUrl.resolve(file);
    if (downloadUri.scheme != 'https' ||
        downloadUri.host != indexUrl.host ||
        downloadUri.port != indexUrl.port ||
        downloadUri.userInfo.isNotEmpty) {
      throw const AppFailure('رابط تحميل التحديث غير مسموح.');
    }
    return UpdateListing._(
      version,
      file,
      bytes,
      digest,
      key,
      notes,
      downloadUri,
    );
  }

  bool newerThan(OtaStatus status) =>
      firmwareVersionCode(version) > firmwareVersionCode(status.firmware);
  void ensureCompatible(OtaStatus status) {
    if (!status.signingReady || !status.layoutReady || !status.available) {
      throw const AppFailure(
        'حدّث إعداد OTA على الروبوت أولاً ثم أعد المحاولة.',
      );
    }
    if (status.keyId != keyId) {
      throw const AppFailure(
        'التحديث المنشور موقّع بمفتاح مختلف عن مفتاح فيمو. لن يتم تثبيته.',
      );
    }
  }
}
