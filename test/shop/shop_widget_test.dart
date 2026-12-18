import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vimo/core/theme/app_theme.dart';
import 'package:vimo/features/shop/data/datasources/shop_gateway.dart';
import 'package:vimo/features/shop/data/repositories/shop_repository_impl.dart';
import 'package:vimo/features/shop/domain/usecases/shop_usecases.dart';
import 'package:vimo/features/shop/presentation/manager/shop_cubit.dart';
import 'package:vimo/features/shop/presentation/screens/shop_screen.dart';

/// All checkout side effects terminate here; tests never launch external apps.
class ShopWidgetGateway implements ShopGateway {
  final opened = <Uri>[];
  final copied = <String>[];
  final shared = <List<ShopReferenceImage>>[];
  List<ShopReferenceImage> picks = [];
  ShopShareAnchor? sharedAnchor;
  bool openResult = true;
  Completer<bool>? pendingOpen;

  @override
  Future<List<ShopReferenceImage>> pickImages() async => picks;
  @override
  Future<bool> openWhatsApp(Uri uri) async {
    opened.add(uri);
    return pendingOpen != null ? pendingOpen!.future : openResult;
  }

  @override
  Future<void> copyText(String text) async {
    copied.add(text);
  }

  @override
  Future<ShopShareOutcome> shareImages({
    required List<ShopReferenceImage> images,
    required String message,
    ShopShareAnchor? anchor,
  }) async {
    shared.add(images);
    sharedAnchor = anchor;
    return ShopShareOutcome.dismissed;
  }
}

final _captureKey = GlobalKey();
bool _fontsLoaded = false;

Future<void> loadShopTestFonts(WidgetTester tester) async {
  if (_fontsLoaded) return;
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
      'MaterialIcons': ['fonts/MaterialIcons-Regular.otf'],
    }.entries) {
      final loader = FontLoader(entry.key);
      for (final path in entry.value) {
        loader.addFont(rootBundle.load(path));
      }
      await loader.load();
    }
  });
  _fontsLoaded = true;
}

Widget shopTestApp({
  required ShopCubit cubit,
  Brightness brightness = Brightness.light,
  double textScale = 1,
}) => RepaintBoundary(
  key: _captureKey,
  child: MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: vimoTheme(brightness),
    locale: const Locale('ar'),
    supportedLocales: const [Locale('ar'), Locale('en')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        disableAnimations: true,
        textScaler: TextScaler.linear(textScale),
      ),
      child: child!,
    ),
    home: BlocProvider.value(value: cubit, child: const ShopScreen()),
  ),
);

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pumpAndSettle(const Duration(milliseconds: 100));
}

Future<void> _tap(WidgetTester tester, String key) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pump();
  final finder = find.byKey(ValueKey(key));
  expect(finder, findsOneWidget);
  await Scrollable.ensureVisible(tester.element(finder), alignment: .5);
  await _settle(tester);
  await tester.tap(finder);
  await _settle(tester);
}

Future<void> _enter(WidgetTester tester, String key, String text) async {
  final finder = find.byKey(ValueKey(key));
  await Scrollable.ensureVisible(tester.element(finder), alignment: .4);
  await tester.pump();
  await tester.enterText(finder, text);
  await tester.pump();
}

Future<ShopCubit> mountShop(
  WidgetTester tester,
  ShopWidgetGateway gateway, {
  Brightness brightness = Brightness.light,
  double width = 412,
  double textScale = 1,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 900);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await loadShopTestFonts(tester);
  final cubit = ShopCubit(ShopUseCases(ShopRepositoryImpl(gateway: gateway)));
  addTearDown(cubit.close);
  await cubit.initialize();
  await tester.pumpWidget(
    shopTestApp(cubit: cubit, brightness: brightness, textScale: textScale),
  );
  await _settle(tester);
  return cubit;
}

Future<void> _fill(WidgetTester tester) async {
  await _enter(tester, 'shop-name', 'اسم تجربة');
  await _enter(tester, 'shop-phone', '+963912345678');
  await _enter(tester, 'shop-city', 'دمشق');
  await _enter(tester, 'shop-address', 'شارع تجريبي');
  await _enter(tester, 'shop-note', 'أفضّل التواصل مساءً');
  FocusManager.instance.primaryFocus?.unfocus();
  await _settle(tester);
}

Future<void> captureShopUi(WidgetTester tester, String name) async {
  if (!const bool.fromEnvironment('SHOP_CAPTURE')) return;
  await _settle(tester);
  final screen = tester.element(find.byType(ShopScreen));
  ScaffoldMessenger.of(screen).clearSnackBars();
  await _settle(tester);
  await tester.runAsync(() async {
    for (final asset in tester.widgetList<Image>(find.byType(Image))) {
      await precacheImage(asset.image, _captureKey.currentContext!);
    }
  });
  await _settle(tester);
  await tester.runAsync(() async {
    final boundary =
        _captureKey.currentContext!.findRenderObject()!
            as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 2);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    final directory = Directory('../validation/shop_v2_ui');
    await directory.create(recursive: true);
    await File(
      '${directory.path}/$name.png',
    ).writeAsBytes(data!.buffer.asUint8List());
    image.dispose();
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'color variants and quantities survive customer edit and create exact WhatsApp message',
    (tester) async {
      final gateway = ShopWidgetGateway();
      final cubit = await mountShop(tester, gateway);
      expect(find.text('متجر فيمو'), findsOneWidget);
      expect(find.byKey(const ValueKey('shop-product-boots')), findsOneWidget);
      expect(find.text('حذاء زهري'), findsNothing);
      expect(gateway.opened, isEmpty);
      await captureShopUi(tester, '01_store_light');
      await _tap(tester, 'shop-product-boots');
      await _tap(tester, 'shop-color-EB8DB6');
      await _tap(tester, 'shop-sheet-quantity-plus');
      expect(
        cubit.state.lines,
        hasLength(1),
        reason: 'Preview cannot add an order line',
      );
      await captureShopUi(tester, '02_color_sheet');
      await _tap(tester, 'shop-add-variant');
      await _tap(tester, 'shop-product-boots');
      await _tap(tester, 'shop-color-292B32');
      await _tap(tester, 'shop-add-variant');
      await _tap(tester, 'shop-product-backpack');
      await _tap(tester, 'shop-color-DF4D59');
      await _tap(tester, 'shop-add-variant');
      expect(cubit.state.preview.keys, containsAll(['boots', 'backpack']));
      expect(cubit.state.lines, hasLength(4));
      expect(
        cubit.state.lines.where((line) => line.productId == 'boots'),
        hasLength(2),
      );
      expect(cubit.state.totalQuantity, 5);
      await _tap(tester, 'shop-continue');
      await _fill(tester);
      await captureShopUi(tester, '03_customer');
      await _tap(tester, 'shop-review');
      expect(cubit.state.step, 2);
      await captureShopUi(tester, '04_review');
      await _tap(tester, 'shop-edit-customer');
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('shop-name')))
            .controller!
            .text,
        'اسم تجربة',
      );
      expect(cubit.state.totalQuantity, 5);
      await _tap(tester, 'shop-review');
      await _tap(tester, 'shop-open-whatsapp');
      expect(gateway.opened, hasLength(1));
      final uri = gateway.opened.single;
      expect(uri.host, 'wa.me');
      expect(uri.path, '/96348511753');
      expect(
        uri.queryParameters['text'],
        allOf(
          contains('حذاء'),
          contains('زهري'),
          contains('أسود'),
          contains('حقيبة'),
          contains('أحمر'),
          contains('الكمية: 2'),
          contains('اسم تجربة'),
        ),
      );
      expect(cubit.state.lines, hasLength(4));
      expect(find.text('تم إرسال الطلب'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'custom colors use live preview and can be ordered together with a second accessory',
    (tester) async {
      final gateway = ShopWidgetGateway();
      final cubit = await mountShop(tester, gateway);
      await _tap(tester, 'shop-product-head_bow');
      await _tap(tester, 'shop-custom-color');
      final slider = tester.widget<Slider>(
        find.byKey(const ValueKey('shop-hue-slider')),
      );
      slider.onChanged!(.44);
      await _settle(tester);
      await captureShopUi(tester, '05_custom_color');
      await _tap(tester, 'shop-apply-color');
      expect(cubit.state.preview['head_bow']!.name, 'لون مخصص');
      await _tap(tester, 'shop-add-variant');
      await _tap(tester, 'shop-product-headset');
      await _tap(tester, 'shop-add-variant');
      expect(cubit.state.preview.keys, containsAll(['head_bow', 'headset']));
      expect(cubit.state.lines, hasLength(3));
      expect(gateway.opened, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'invalid customer fields focus first error and cannot launch WhatsApp',
    (tester) async {
      final gateway = ShopWidgetGateway();
      final cubit = await mountShop(tester, gateway);
      await _tap(tester, 'shop-continue');
      await _tap(tester, 'shop-review');
      expect(cubit.state.step, 1);
      expect(
        cubit.state.fieldErrors.keys,
        containsAll(['name', 'phone', 'city']),
      );
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('shop-name')))
            .focusNode!
            .hasFocus,
        isTrue,
      );
      expect(gateway.opened, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'reference images use separate explicit share action and preserve draft when dismissed',
    (tester) async {
      final gateway = ShopWidgetGateway();
      gateway.picks = [
        ShopReferenceImage(
          id: 'ref-1',
          fileName: 'inspiration.png',
          mimeType: 'image/png',
          bytes: base64Decode(
            'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
          ),
        ),
      ];
      final cubit = await mountShop(tester, gateway);
      await _enter(tester, 'shop-custom-request', 'حقيبة بلونين مع حرف م');
      await _tap(tester, 'shop-pick-images');
      expect(cubit.state.referenceImages, hasLength(1));
      expect(gateway.shared, isEmpty);
      await captureShopUi(tester, '06_custom_request');
      await _tap(tester, 'shop-continue');
      await _fill(tester);
      await _tap(tester, 'shop-review');
      await _tap(tester, 'shop-share-images');
      expect(gateway.shared, hasLength(1));
      expect(gateway.sharedAnchor, isNotNull);
      expect(gateway.sharedAnchor!.width, greaterThan(48));
      expect(cubit.state.referenceImages, hasLength(1));
      expect(cubit.state.customRequest, 'حقيبة بلونين مع حرف م');
      expect(gateway.opened, isEmpty);
      expect(find.text('تم إرسال الطلب'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  for (final brightness in Brightness.values) {
    testWidgets(
      'all shop stages and color sheet fit320px with2x Arabic text in ${brightness.name}',
      (tester) async {
        final gateway = ShopWidgetGateway();
        final cubit = await mountShop(
          tester,
          gateway,
          width: 320,
          textScale: 2,
          brightness: brightness,
        );
        expect(tester.takeException(), isNull);
        await captureShopUi(tester, '07_${brightness.name}_320_text2');
        await _tap(tester, 'shop-product-backpack');
        await _tap(tester, 'shop-color-EB8DB6');
        expect(tester.takeException(), isNull);
        await _tap(tester, 'shop-add-variant');
        await _tap(tester, 'shop-continue');
        await _fill(tester);
        expect(tester.takeException(), isNull);
        await _tap(tester, 'shop-review');
        expect(cubit.state.step, 2);
        await _tap(tester, 'shop-message-expansion');
        expect(tester.takeException(), isNull);
        await _tap(tester, 'shop-open-whatsapp');
        expect(gateway.opened, hasLength(1));
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'tablet dark multi-accessory preview and review render without overflow',
    (tester) async {
      final gateway = ShopWidgetGateway();
      final cubit = await mountShop(
        tester,
        gateway,
        width: 1000,
        brightness: Brightness.dark,
      );
      for (final id in [
        'boots',
        'head_bow',
        'necktie',
        'headset',
        'backpack',
        'phone_holder',
      ]) {
        cubit.addItem(id, const ShopColor(name: 'بنفسجي', argb: 0xFF6959C8));
      }
      await _settle(tester);
      await captureShopUi(tester, '08_tablet_dark_combined');
      await _tap(tester, 'shop-continue');
      await _fill(tester);
      await _tap(tester, 'shop-review');
      await captureShopUi(tester, '09_tablet_dark_review');
      expect(cubit.state.totalQuantity, 7);
      expect(tester.takeException(), isNull);
    },
  );
}
