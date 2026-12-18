import 'dart:convert';
import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';
import 'package:vimo/core/utils.dart';

const otaBoard = 'esp32c3-supermini-4mb';
const otaLayout = 'esp32c3-4m-min-spiffs-v1';
const otaMaxImageBytes = 0x1e0000;

int firmwareVersionCode(String value) {
  if (!RegExp(
    r'^(0|[1-9][0-9]{0,2})\.(0|[1-9][0-9]{0,2})\.(0|[1-9][0-9]{0,2})$',
  ).hasMatch(value)) {
    throw const AppFailure('رقم إصدار الملف غير صالح.');
  }
  final p = value.split('.').map(int.parse).toList();
  return p[0] * 1000000 + p[1] * 1000 + p[2];
}

String _hex(List<int> bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

/// A single .vimo file: ASCII VIMOOTA1 + LE uint32 JSON length + JSON + app.bin.
/// This class checks FORMAT/INTEGRITY. The ROBOT verifies the publisher's RSA
/// signature against its pinned public key before any flash erase/write.
class FirmwarePackage {
  FirmwarePackage._(this.manifest, this.image);
  final Map<String, dynamic> manifest;
  final Uint8List image;
  String get version => manifest['version'] as String;
  String get keyId => manifest['key_id'] as String;
  String get elfSha256 => manifest['elf_sha256'] as String;
  int get imageSize => image.length;

  static Future<FirmwarePackage> parse(Uint8List bytes) async {
    if (bytes.length < 12 ||
        bytes.length > otaMaxImageBytes + 2060 ||
        ascii.decode(bytes.sublist(0, 8), allowInvalid: true) != 'VIMOOTA1') {
      throw const AppFailure(
        'اختر ملف تحديث VIMO بامتداد .vimo، وليس ZIP أو BIN أو APK.',
      );
    }
    final headerLength = ByteData.sublistView(
      bytes,
      8,
      12,
    ).getUint32(0, Endian.little);
    if (headerLength < 100 ||
        headerLength > 2048 ||
        12 + headerLength >= bytes.length) {
      throw const AppFailure('ملف التحديث ناقص أو تالف. أعد تحميله.');
    }
    Map<String, dynamic> m;
    try {
      final decoded = jsonDecode(
        utf8.decode(bytes.sublist(12, 12 + headerLength)),
      );
      if (decoded is! Map<String, dynamic>) throw const FormatException();
      m = decoded;
    } catch (_) {
      throw const AppFailure('بيانات ملف التحديث غير صالحة.');
    }
    const fields = {
      'format',
      'product',
      'board',
      'layout',
      'version',
      'image_size',
      'sha256',
      'elf_sha256',
      'key_id',
      'signature',
    };
    if (m.keys.toSet().difference(fields).isNotEmpty ||
        !fields.every(m.containsKey) ||
        m['format'] is! int ||
        m['format'] != 1 ||
        m['product'] != 'VIMO' ||
        m['board'] != otaBoard ||
        m['layout'] != otaLayout ||
        m['image_size'] is! int ||
        m['version'] is! String ||
        m['signature'] is! String) {
      throw const AppFailure(
        'هذا الملف ليس تحديثاً متوافقاً مع لوحة فيمو ESP32-C3 4MB.',
      );
    }
    firmwareVersionCode(m['version'] as String);
    for (final key in ['sha256', 'elf_sha256', 'key_id']) {
      final n = key == 'key_id' ? 16 : 64;
      if (m[key] is! String ||
          !RegExp('^[a-f0-9]{$n}\$').hasMatch(m[key] as String)) {
        throw const AppFailure('بصمة ملف التحديث غير صالحة.');
      }
    }
    try {
      if ((m['signature'] as String).length != 344 ||
          base64Decode(m['signature'] as String).length != 256) {
        throw const FormatException();
      }
    } catch (_) {
      throw const AppFailure('توقيع ملف التحديث ناقص أو غير صالح.');
    }
    final size = m['image_size'] as int;
    if (size < 1024 ||
        size > otaMaxImageBytes ||
        bytes.length != 12 + headerLength + size) {
      throw const AppFailure(
        'حجم ملف التحديث غير صالح أو يتجاوز ذاكرة الروبوت.',
      );
    }
    final image = Uint8List.fromList(bytes.sublist(12 + headerLength));
    if (image[0] != 0xe9 ||
        image[1] < 1 ||
        image[1] > 16 ||
        image[12] != 5 ||
        image[13] != 0 ||
        image[32] != 0x32 ||
        image[33] != 0x54 ||
        image[34] != 0xcd ||
        image[35] != 0xab ||
        _hex(image.sublist(176, 208)) != m['elf_sha256']) {
      throw const AppFailure(
        'الملف لا يحتوي برنامج ESP32-C3 صالحاً؛ لا تستخدم ملف الفلاش المدمج.',
      );
    }
    final digest = _hex((await Sha256().hash(image)).bytes);
    if (digest != m['sha256'])
      throw const AppFailure(
        'فحص سلامة الملف فشل. أعد تنزيله من صاحب المشروع.',
      );
    return FirmwarePackage._(Map<String, dynamic>.unmodifiable(m), image);
  }
}
