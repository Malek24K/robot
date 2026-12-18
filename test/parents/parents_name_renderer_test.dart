import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vimo/features/parents/data/datasources/child_name_renderer.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'bundled-font child names produce bounded nonempty 128x16 MSB-first bitmaps',
    (tester) async {
      final capturePath = const String.fromEnvironment('VIMO_NAME_CAPTURE_DIR');
      final records = <Map<String, Object>>[];
      await tester.runAsync(() async {
        for (final entry in {
          'VimoArabic': [
            'assets/fonts/NotoSansArabic-Regular.ttf',
            'assets/fonts/NotoSansArabic-Bold.ttf',
          ],
          'VimoLatin': [
            'assets/fonts/NotoSans-Regular.ttf',
            'assets/fonts/NotoSans-Bold.ttf',
          ],
        }.entries) {
          final loader = FontLoader(entry.key);
          for (final path in entry.value) {
            loader.addFont(rootBundle.load(path));
          }
          await loader.load();
        }
        const renderer = OledChildNameRenderer();
        final outputs = <String>{};
        for (final name in ['ليان', 'Adam', 'عبد الرحمن']) {
          final encoded = await renderer.render(name);
          final bytes = base64Decode(encoded);
          expect(bytes, hasLength(256));
          expect(encoded.length, 344);
          var left = 128, right = -1, top = 16, bottom = -1, lit = 0;
          for (var y = 0; y < 16; y++) {
            for (var x = 0; x < 128; x++) {
              if ((bytes[y * 16 + (x >> 3)] & (128 >> (x & 7))) != 0) {
                if (x < left) left = x;
                if (x > right) right = x;
                if (y < top) top = y;
                if (y > bottom) bottom = y;
                lit++;
              }
            }
          }
          expect(
            lit,
            greaterThan(8),
            reason: 'Name must have real visible glyph pixels',
          );
          expect(left, greaterThanOrEqualTo(0));
          expect(right, lessThan(128));
          expect(top, greaterThanOrEqualTo(0));
          expect(bottom, lessThan(16));
          outputs.add(encoded);
          records.add({
            'name': name,
            'width': 128,
            'height': 16,
            'bbox': [left, top, right, bottom],
            'ink_width': right - left + 1,
            'ink_height': bottom - top + 1,
            'lit_pixels': lit,
            'bitmap_base64': encoded,
          });
        }
        expect(
          outputs,
          hasLength(3),
          reason:
              'Different shaped names must not become the same replacement glyphs',
        );
        if (capturePath.isNotEmpty) {
          final directory = Directory(capturePath)..createSync(recursive: true);
          File('${directory.path}/child_name_bitmaps.json').writeAsStringSync(
            '${const JsonEncoder.withIndent('  ').convert(records)}\n',
          );
        }
      });
    },
  );
}
