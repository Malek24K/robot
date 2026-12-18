import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:vimo/core/assets.dart';
import 'package:vimo/core/theme/app_theme.dart';
import 'package:vimo/features/shop/data/datasources/shop_catalog.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'bundled Arabic, Latin fallback, mark and font license are available',
    () async {
      for (final path in [
        AppAssets.arabicRegular,
        AppAssets.arabicBold,
        AppAssets.latinRegular,
        AppAssets.latinBold,
      ]) {
        final bytes = await rootBundle.load(path);
        expect(bytes.lengthInBytes, greaterThan(200000), reason: path);
        expect(
          bytes.getUint32(0),
          0x00010000,
          reason: '$path is a TrueType font',
        );
      }
      final mark = await rootBundle.load(AppAssets.brandMark);
      expect(mark.getUint32(0), 0x89504e47);
      expect(
        await rootBundle.loadString(AppAssets.fontLicense),
        contains('SIL OPEN FONT LICENSE'),
      );
      expect(
        vimoTheme().textTheme.bodyMedium!.fontFamily,
        AppTypography.arabicFamily,
      );
      expect(
        vimoTheme().textTheme.bodyMedium!.fontFamilyFallback,
        contains(AppTypography.latinFamily),
      );
    },
  );

  test('shop uses the two bundled cream robot base images', () async {
    expect(shopCatalog.length, 8);
    expect(shopCatalog.where((p) => p.id == 'boots').length, 1);
    for (final path in [
      'assets/shop/vimo_front.png',
      'assets/shop/vimo_back.png',
    ]) {
      final bytes = await rootBundle.load(path);
      expect(bytes.lengthInBytes, greaterThan(24), reason: path);
      expect(bytes.getUint32(0), 0x89504e47, reason: path);
      expect(bytes.getUint32(4), 0x0d0a1a0a, reason: path);
      expect(bytes.getUint32(16), greaterThanOrEqualTo(1000));
      expect(bytes.getUint32(20), greaterThanOrEqualTo(1000));
    }
  });
}
