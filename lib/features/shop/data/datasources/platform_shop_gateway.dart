import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../domain/entities/shop_models.dart';
import 'shop_gateway.dart';

typedef ShopImagePicker = Future<FilePickerResult?> Function();
typedef ShopUrlOpener = Future<bool> Function(Uri uri);
typedef ShopFileSharer =
    Future<ShareResult> Function(
      List<XFile> files, {
      required String text,
      required List<String> fileNameOverrides,
      Rect? sharePositionOrigin,
    });
typedef ShopTextCopier = Future<void> Function(String text);

/// Platform effects live here; neither the Cubit nor Domain imports plugins.
/// Opening a chat or share sheet is only a handoff, never proof of delivery.
class PlatformShopGateway implements ShopGateway {
  PlatformShopGateway({
    ShopImagePicker? imagePicker,
    ShopUrlOpener? urlOpener,
    ShopFileSharer? fileSharer,
    ShopTextCopier? textCopier,
  }) : _imagePicker = imagePicker ?? _pick,
       _urlOpener = urlOpener ?? _open,
       _fileSharer = fileSharer ?? _share,
       _textCopier = textCopier ?? _copy;

  static const maxImages = 4;
  static const maxImageBytes = 8 * 1024 * 1024;
  static const maxTotalBytes = 20 * 1024 * 1024;
  static const maxImageAxis = 8192;
  static const maxDecodedPixels = 32 * 1000 * 1000;
  static int _imageSequence = 0;

  final ShopImagePicker _imagePicker;
  final ShopUrlOpener _urlOpener;
  final ShopFileSharer _fileSharer;
  final ShopTextCopier _textCopier;

  static Future<FilePickerResult?> _pick() => FilePicker.platform.pickFiles(
    dialogTitle: 'اختر صورًا لفكرة طلبك',
    type: FileType.custom,
    allowedExtensions: const ['jpg', 'jpeg', 'png', 'webp'],
    allowMultiple: true,
    withData: false,
    withReadStream: true,
  );

  static Future<bool> _open(Uri uri) => launchUrl(
    uri,
    mode: LaunchMode.externalApplication,
    webOnlyWindowName: '_blank',
  );

  static Future<void> _copy(String text) =>
      Clipboard.setData(ClipboardData(text: text));

  static Future<ShareResult> _share(
    List<XFile> files, {
    required String text,
    required List<String> fileNameOverrides,
    Rect? sharePositionOrigin,
  }) {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.linux) {
      throw const ShopFailure(
        'share_unsupported',
        'مشاركة الصور غير مدعومة على هذا الجهاز. افتح واتساب وأرفق الصور من جهازك.',
      );
    }
    // Do not silently download reference photos when the browser cannot share.
    // The caller can still open the direct chat and attach them in WhatsApp.
    Share.downloadFallbackEnabled = false;
    return Share.shareXFiles(
      files,
      text: text,
      fileNameOverrides: fileNameOverrides,
      sharePositionOrigin: sharePositionOrigin,
    );
  }

  @override
  Future<List<ShopReferenceImage>> pickImages() async {
    try {
      final result = await _imagePicker();
      if (result == null || result.files.isEmpty) return const [];
      if (result.files.length > maxImages) {
        throw const ShopFailure('image_count', 'يمكنك اختيار 4 صور كحد أقصى.');
      }
      if (result.files.any((file) => file.size > maxImageBytes)) {
        throw const ShopFailure(
          'image_size',
          'حجم كل صورة يجب ألا يتجاوز 8 ميغابايت.',
        );
      }
      if (result.files.fold<int>(0, (sum, file) => sum + file.size) >
          maxTotalBytes) {
        throw const ShopFailure(
          'image_total_size',
          'مجموع أحجام الصور يجب ألا يتجاوز 20 ميغابايت.',
        );
      }
      final images = <ShopReferenceImage>[];
      var actualTotal = 0;
      for (final file in result.files) {
        final bytes = await _readBounded(file);
        actualTotal += bytes.length;
        if (actualTotal > maxTotalBytes) {
          throw const ShopFailure(
            'image_total_size',
            'مجموع أحجام الصور يجب ألا يتجاوز 20 ميغابايت.',
          );
        }
        final mime = _imageMime(bytes);
        if (mime == null) {
          throw const ShopFailure(
            'image_type',
            'اختر صورة صالحة بصيغة JPG أو PNG أو WebP.',
          );
        }
        // Byte limits alone do not bound a highly compressed image's bitmap.
        // Inspect metadata before decoding and probe only a tiny thumbnail.
        // The reference bytes themselves are retained unchanged for sharing.
        await _validateDecodableImage(bytes);
        final fileName = file.name
            .split(RegExp(r'[/\\]'))
            .last
            .replaceAll(RegExp(r'[\x00-\x1F\x7F]'), '')
            .trim();
        images.add(
          ShopReferenceImage(
            id: '${DateTime.now().microsecondsSinceEpoch}_${_imageSequence++}',
            fileName: fileName.isEmpty ? 'صورة مرجعية' : fileName,
            mimeType: mime,
            bytes: bytes,
          ),
        );
      }
      return images;
    } on ShopFailure {
      rethrow;
    } catch (_) {
      throw const ShopFailure(
        'image_pick_failed',
        'تعذّر فتح الصور. جرّب اختيارها مرة أخرى من جهازك.',
      );
    }
  }

  static Future<Uint8List> _readBounded(PlatformFile file) async {
    final existing = file.bytes;
    if (existing != null) {
      if (existing.length > maxImageBytes) {
        throw const ShopFailure(
          'image_size',
          'حجم كل صورة يجب ألا يتجاوز 8 ميغابايت.',
        );
      }
      return existing;
    }
    final stream = file.readStream;
    if (stream == null) {
      throw const ShopFailure(
        'image_read_failed',
        'تعذّر قراءة الصورة. احفظها على جهازك ثم اخترها مجددًا.',
      );
    }
    final builder = BytesBuilder(copy: false);
    await for (final chunk in stream.timeout(const Duration(seconds: 30))) {
      if (builder.length + chunk.length > maxImageBytes) {
        throw const ShopFailure(
          'image_size',
          'حجم كل صورة يجب ألا يتجاوز 8 ميغابايت.',
        );
      }
      builder.add(chunk);
    }
    return builder.takeBytes();
  }

  static String? _imageMime(Uint8List bytes) {
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4e &&
        bytes[3] == 0x47 &&
        bytes[4] == 0x0d &&
        bytes[5] == 0x0a &&
        bytes[6] == 0x1a &&
        bytes[7] == 0x0a) {
      return 'image/png';
    }
    if (bytes.length >= 3 &&
        bytes[0] == 0xff &&
        bytes[1] == 0xd8 &&
        bytes[2] == 0xff) {
      return 'image/jpeg';
    }
    if (bytes.length >= 12 &&
        String.fromCharCodes(bytes.sublist(0, 4)) == 'RIFF' &&
        String.fromCharCodes(bytes.sublist(8, 12)) == 'WEBP') {
      return 'image/webp';
    }
    return null;
  }

  static Future<void> _validateDecodableImage(Uint8List bytes) async {
    ui.Codec? codec;
    ui.Image? thumbnail;
    try {
      // Reading format metadata ourselves also works in web renderers where
      // ImageDescriptor.width/height for encoded data are not guaranteed.
      final dimensions = _encodedDimensions(bytes);
      if (dimensions == null) {
        throw const ShopFailure(
          'image_decode_failed',
          'تعذّر عرض إحدى الصور. اختر صورة JPG أو PNG أو WebP سليمة.',
        );
      }
      final (width, height) = dimensions;
      if (width <= 0 ||
          height <= 0 ||
          width > maxImageAxis ||
          height > maxImageAxis ||
          width * height > maxDecodedPixels) {
        throw const ShopFailure(
          'image_dimensions',
          'دقة الصورة كبيرة جدًا. احفظ نسخة أصغر من الصورة ثم أرفقها مجددًا.',
        );
      }
      final scale = math.min(1.0, 96 / math.max(width, height));
      codec = await ui.instantiateImageCodec(
        bytes,
        targetWidth: math.max(1, (width * scale).round()),
        targetHeight: math.max(1, (height * scale).round()),
        allowUpscaling: false,
      );
      thumbnail = (await codec.getNextFrame()).image;
    } on ShopFailure {
      rethrow;
    } catch (_) {
      throw const ShopFailure(
        'image_decode_failed',
        'تعذّر عرض إحدى الصور. اختر صورة JPG أو PNG أو WebP سليمة.',
      );
    } finally {
      thumbnail?.dispose();
      codec?.dispose();
    }
  }

  /// Bounds-only metadata parser. The platform codec still verifies the actual
  /// payload afterward; a correct signature/header is not proof of a valid image.
  static (int, int)? _encodedDimensions(Uint8List bytes) {
    final data = ByteData.sublistView(bytes);
    final mime = _imageMime(bytes);
    if (mime == 'image/png') {
      if (bytes.length < 33 ||
          data.getUint32(8) != 13 ||
          String.fromCharCodes(bytes.sublist(12, 16)) != 'IHDR') {
        return null;
      }
      return (data.getUint32(16), data.getUint32(20));
    }
    if (mime == 'image/jpeg') {
      var position = 2;
      while (position + 1 < bytes.length) {
        if (bytes[position++] != 0xff) return null;
        while (position < bytes.length && bytes[position] == 0xff) {
          position++;
        }
        if (position >= bytes.length) return null;
        final marker = bytes[position++];
        if (marker == 0xda || marker == 0xd9) return null;
        if (marker == 0x01 || marker >= 0xd0 && marker <= 0xd8) continue;
        if (position + 2 > bytes.length) return null;
        final length = data.getUint16(position);
        if (length < 2 || position + length > bytes.length) return null;
        if (const {
          0xc0,
          0xc1,
          0xc2,
          0xc3,
          0xc5,
          0xc6,
          0xc7,
          0xc9,
          0xca,
          0xcb,
          0xcd,
          0xce,
          0xcf,
        }.contains(marker)) {
          if (length < 8) return null;
          return (data.getUint16(position + 5), data.getUint16(position + 3));
        }
        position += length;
      }
    }
    if (mime == 'image/webp') {
      var position = 12;
      while (position + 8 <= bytes.length) {
        final type = String.fromCharCodes(
          bytes.sublist(position, position + 4),
        );
        final length = data.getUint32(position + 4, Endian.little);
        final begin = position + 8;
        if (begin + length > bytes.length) return null;
        if (type == 'VP8X' && length >= 10) {
          int read24(int index) =>
              bytes[index] | bytes[index + 1] << 8 | bytes[index + 2] << 16;
          return (1 + read24(begin + 4), 1 + read24(begin + 7));
        }
        if (type == 'VP8L' && length >= 5 && bytes[begin] == 0x2f) {
          final bits = data.getUint32(begin + 1, Endian.little);
          return (1 + (bits & 0x3fff), 1 + ((bits >> 14) & 0x3fff));
        }
        if (type == 'VP8 ' &&
            length >= 10 &&
            bytes[begin + 3] == 0x9d &&
            bytes[begin + 4] == 0x01 &&
            bytes[begin + 5] == 0x2a) {
          return (
            data.getUint16(begin + 6, Endian.little) & 0x3fff,
            data.getUint16(begin + 8, Endian.little) & 0x3fff,
          );
        }
        position = begin + length + (length.isOdd ? 1 : 0);
      }
    }
    return null;
  }

  @override
  Future<bool> openWhatsApp(Uri uri) async {
    if (uri.scheme != 'https' ||
        uri.host != 'wa.me' ||
        uri.path != '/+963985717856' ||
        uri.hasFragment ||
        uri.userInfo.isNotEmpty ||
        uri.port != 443) {
      throw const ShopFailure('chat_link', 'رابط طلب واتساب غير صالح.');
    }
    try {
      return await _urlOpener(uri);
    } catch (_) {
      throw const ShopFailure(
        'chat_unavailable',
        'تعذّر فتح واتساب. انسخ تفاصيل الطلب وأرسلها إلى +963985717856.',
      );
    }
  }

  @override
  Future<ShopShareOutcome> shareImages({
    required List<ShopReferenceImage> images,
    required String message,
    ShopShareAnchor? anchor,
  }) async {
    if (images.isEmpty) return ShopShareOutcome.dismissed;
    if (images.length > maxImages ||
        images.any((image) => image.bytes.length > maxImageBytes) ||
        images.fold<int>(0, (sum, image) => sum + image.bytes.length) >
            maxTotalBytes) {
      throw const ShopFailure(
        'image_size',
        'الصور تتجاوز الحد المسموح للمشاركة.',
      );
    }
    try {
      final files = <XFile>[];
      final names = <String>[];
      for (var i = 0; i < images.length; i++) {
        final image = images[i];
        final mime = _imageMime(image.bytes);
        if (mime == null) {
          throw const ShopFailure('image_type', 'تعذّر مشاركة صورة غير صالحة.');
        }
        final extension = switch (mime) {
          'image/png' => 'png',
          'image/webp' => 'webp',
          _ => 'jpg',
        };
        final name = 'vimo_reference_${i + 1}.$extension';
        files.add(XFile.fromData(image.bytes, mimeType: mime, name: name));
        names.add(name);
      }
      final origin =
          anchor != null &&
              anchor.width > 0 &&
              anchor.height > 0 &&
              [
                anchor.x,
                anchor.y,
                anchor.width,
                anchor.height,
              ].every((value) => value.isFinite)
          ? Rect.fromLTWH(anchor.x, anchor.y, anchor.width, anchor.height)
          : const Rect.fromLTWH(1, 1, 1, 1);
      final result = await _fileSharer(
        files,
        text: message,
        fileNameOverrides: names,
        sharePositionOrigin: origin,
      );
      return switch (result.status) {
        ShareResultStatus.success => ShopShareOutcome.completed,
        ShareResultStatus.dismissed => ShopShareOutcome.dismissed,
        ShareResultStatus.unavailable => ShopShareOutcome.unavailable,
      };
    } on ShopFailure {
      rethrow;
    } catch (_) {
      throw const ShopFailure(
        'share_failed',
        'تعذّرت مشاركة الصور. افتح محادثة واتساب وأرفق الصور من جهازك.',
      );
    }
  }

  @override
  Future<void> copyText(String text) async {
    try {
      await _textCopier(text);
    } catch (_) {
      throw const ShopFailure(
        'copy_failed',
        'تعذّر النسخ. يمكنك تحديد نص الطلب ونسخه.',
      );
    }
  }
}
