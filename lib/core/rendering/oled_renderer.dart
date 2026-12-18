import 'dart:convert';
import 'dart:ui' as ui;
import 'dart:typed_data';
import 'package:flutter/painting.dart';
import 'package:vimo/core/utils.dart';
import 'package:vimo/core/constants/app_fonts.dart';

/// Rasterize with Flutter's Unicode shaping; firmware copies only rows 20..61.
/// All payloads are MSB-first, row-major 128x42 (672 bytes / 896 base64 chars).
class OledRenderer {
  static const width = 128, height = 42;
  static TextDirection direction(String value) {
    for (final rune in value.runes) {
      if ((rune >= 0x600 && rune <= 0x8ff) ||
          (rune >= 0xfb50 && rune <= 0xfeff))
        return TextDirection.rtl;
      if ((rune >= 65 && rune <= 90) || (rune >= 97 && rune <= 122))
        return TextDirection.ltr;
    }
    return TextDirection.rtl;
  }

  static TextPainter _painter(String text, double size) => TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        color: const ui.Color(0xffffffff),
        fontFamily: AppFonts.arabic,
        fontFamilyFallback: AppFonts.fallback,
        fontSize: size,
        fontWeight: FontWeight.w600,
        height: 1.08,
      ),
    ),
    textAlign: TextAlign.center,
    textDirection: direction(text),
  );
  static List<String>? _lines(String text, double size) {
    final lines = <String>[];
    for (final paragraph in text.split('\n')) {
      var line = '';
      for (final word
          in paragraph.split(RegExp(r'[ \t]+')).where((w) => w.isNotEmpty)) {
        final alone = _painter(word, size)..layout();
        final fits = alone.width <= 120;
        alone.dispose();
        if (!fits)
          return null; // Never split a word into a clipped/offscreen glyph.
        final candidate = line.isEmpty ? word : '$line $word';
        final p = _painter(candidate, size)..layout();
        if (p.width > 120) {
          lines.add(line);
          line = word;
        } else {
          line = candidate;
        }
        p.dispose();
      }
      lines.add(
        line,
      ); // Explicit newlines, including blank lines, are retained.
    }
    return lines;
  }

  static Future<List<String>> textFrames(String raw, {int maxPages = 8}) async {
    final text = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n').trim();
    if (text.isEmpty || text.runes.length > 280)
      throw const AppFailure('اكتب رسالة من 1 إلى 280 حرفاً.');
    List<String>? lines;
    var size = 28.0;
    // Largest font fitting the COMPLETE short message in one frame.
    for (; size >= 10; size--) {
      lines = _lines(text, size);
      if (lines == null) continue;
      final p = _painter(lines.join('\n'), size)..layout(maxWidth: 120);
      final fits = p.height <= 38;
      p.dispose();
      if (fits) return [await _text(lines, size)];
    }
    // Longer messages use readable paginated text, without dropping any line.
    size = 12;
    lines = _lines(text, size);
    if (lines == null) {
      size = 10;
      lines = _lines(text, size);
    }
    if (lines == null)
      throw const AppFailure(
        'في الرسالة كلمة طويلة جداً للشاشة؛ أضف مسافة أو اختصرها.',
      );
    final pages = <String>[];
    var page = <String>[];
    for (final line in lines) {
      final p = _painter([...page, line].join('\n'), size)
        ..layout(maxWidth: 120);
      final fits = p.height <= 38;
      p.dispose();
      if (!fits && page.isNotEmpty) {
        pages.add(await _text(page, size));
        page = [];
      }
      page.add(line);
    }
    if (page.isNotEmpty) pages.add(await _text(page, size));
    if (pages.length > maxPages)
      throw AppFailure(
        'الرسالة تحتاج أكثر من $maxPages صفحات؛ اختصرها قليلاً.',
      );
    return pages;
  }

  static Future<String> _text(List<String> lines, double size) async {
    final p = _painter(lines.join('\n'), size)
      ..layout(minWidth: 120, maxWidth: 120);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawColor(const ui.Color(0xff000000), ui.BlendMode.src);
    canvas.clipRect(const Rect.fromLTWH(4, 2, 120, 38));
    p.paint(canvas, Offset(4, (height - p.height) / 2));
    p.dispose();
    return _encode(recorder);
  }

  static Future<String> symbol(String style) async {
    final recorder = ui.PictureRecorder();
    final c = Canvas(recorder);
    c.drawColor(const ui.Color(0xff000000), ui.BlendMode.src);
    final p = Paint()..color = const ui.Color(0xffffffff);
    if (style == 'heart') {
      final heart = Path()
        ..moveTo(64, 36)
        ..cubicTo(17, 10, 53, -1, 64, 12)
        ..cubicTo(75, -1, 111, 10, 64, 36)
        ..close();
      c.drawPath(heart, p);
    } else if (style == 'cheer') {
      c.drawPath(
        Path()
          ..moveTo(64, 3)
          ..lineTo(69, 15)
          ..lineTo(85, 17)
          ..lineTo(73, 26)
          ..lineTo(77, 39)
          ..lineTo(64, 32)
          ..lineTo(51, 39)
          ..lineTo(55, 26)
          ..lineTo(43, 17)
          ..lineTo(59, 15)
          ..close(),
        p,
      );
    } else if (style == 'letter') {
      p
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2;
      c.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(38, 7, 52, 29),
          const Radius.circular(3),
        ),
        p,
      );
      c.drawPath(
        Path()
          ..moveTo(39, 8)
          ..lineTo(64, 25)
          ..lineTo(89, 8),
        p,
      );
    } else {
      c.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(39, 9, 19, 25),
          const Radius.circular(8),
        ),
        p,
      );
      c.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(70, 9, 19, 25),
          const Radius.circular(8),
        ),
        p,
      );
    }
    return _encode(recorder);
  }

  static Future<String> _encode(ui.PictureRecorder recorder) async {
    final picture = recorder.endRecording();
    final image = await picture.toImage(width, height);
    picture.dispose();
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    image.dispose();
    if (data == null) throw const AppFailure('تعذّر تجهيز صورة الرسالة.');
    final bits = Uint8List(672);
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final offset = (y * width + x) * 4;
        if (data.getUint8(offset) > 90 ||
            data.getUint8(offset + 1) > 90 ||
            data.getUint8(offset + 2) > 90) {
          final bit = y * width + x;
          bits[bit >> 3] |= 128 >> (bit & 7);
        }
      }
    }
    return base64Encode(bits);
  }
}
