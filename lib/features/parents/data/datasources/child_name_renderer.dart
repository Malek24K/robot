import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/painting.dart';
import 'package:vimo/core/constants/app_fonts.dart';
import 'package:vimo/core/rendering/oled_renderer.dart';
import '../../domain/entities/parents_models.dart';

abstract interface class ChildNameRenderer {
  Future<String> render(String name);
}

/// Local Unicode shaping with bundled fonts. Exactly 128x16, row-major,
/// MSB-first (256 bytes). Child names never pass through a remote renderer.
class OledChildNameRenderer implements ChildNameRenderer {
  const OledChildNameRenderer();
  @override
  Future<String> render(String name) async {
    final painter = TextPainter(
      text: TextSpan(
        text: name,
        style: const TextStyle(
          fontFamily: AppFonts.arabic,
          fontFamilyFallback: AppFonts.fallback,
          fontSize: 32,
          fontWeight: FontWeight.w700,
          color: ui.Color(0xffffffff),
        ),
      ),
      textDirection: OledRenderer.direction(name),
      maxLines: 1,
    )..layout();
    ui.Picture? shapedPicture, outputPicture;
    ui.Image? shaped, image;
    try {
      final w = painter.width.ceil() + 16, h = painter.height.ceil() + 16;
      if (w < 1 || h < 1 || w * h > 262144) {
        throw const ParentsFailure(
          'name_render',
          'استخدم اسمًا أقصر لعرضه على فيمو.',
        );
      }
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder)
        ..drawColor(const ui.Color(0xff000000), BlendMode.src);
      painter.paint(canvas, const Offset(8, 8));
      shapedPicture = recorder.endRecording();
      shaped = await shapedPicture.toImage(w, h);
      final source = await shaped.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      if (source == null)
        throw const ParentsFailure(
          'name_render',
          'تعذّر تجهيز اسم الطفل لشاشة فيمو.',
        );
      var left = w, top = h, right = -1, bottom = -1;
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w; x++) {
          if (source.getUint8((y * w + x) * 4) <= 20) continue;
          if (x < left) left = x;
          if (x > right) right = x;
          if (y < top) top = y;
          if (y > bottom) bottom = y;
        }
      }
      if (right < left || bottom < top) {
        throw const ParentsFailure(
          'name_render',
          'اكتب اسمًا بحروف يمكن عرضها على شاشة فيمو.',
        );
      }
      // Fit actual glyph ink, not the font's tall Arabic line metrics. This
      // keeps short Arabic names readable in the OLED's 16-pixel name row.
      final ink = Rect.fromLTRB(
        left.toDouble(),
        top.toDouble(),
        (right + 1).toDouble(),
        (bottom + 1).toDouble(),
      );
      final fit = (124 / ink.width) < (14 / ink.height)
          ? 124 / ink.width
          : 14 / ink.height;
      final outputRecorder = ui.PictureRecorder();
      final target = Canvas(outputRecorder)
        ..drawColor(const ui.Color(0xff000000), BlendMode.src);
      target.drawImageRect(
        shaped,
        ink,
        Rect.fromCenter(
          center: const Offset(64, 8),
          width: ink.width * fit,
          height: ink.height * fit,
        ),
        Paint()..filterQuality = FilterQuality.high,
      );
      outputPicture = outputRecorder.endRecording();
      image = await outputPicture.toImage(128, 16);
      final rgba = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (rgba == null)
        throw const ParentsFailure(
          'name_render',
          'تعذّر تجهيز اسم الطفل لشاشة فيمو.',
        );
      final bits = Uint8List(256);
      for (var i = 0; i < 128 * 16; i++) {
        if (rgba.getUint8(i * 4) > 90) bits[i >> 3] |= 128 >> (i & 7);
      }
      return base64Encode(bits);
    } finally {
      image?.dispose();
      shaped?.dispose();
      outputPicture?.dispose();
      shapedPicture?.dispose();
      painter.dispose();
    }
  }
}
