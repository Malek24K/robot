// Regression checks for the visual-only shop refresh. OS handoffs are faked;
// these tests do not send a WhatsApp message or exercise a device image picker.
// The uploaded source contains lib only. A transparent 1x1 PNG substitutes ONLY
// the two missing robot asset reads inside this test bundle. It is never saved
// to assets, shipped as artwork, or used to claim a real shop visual capture.
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:vimo/core/theme/app_theme.dart';
import 'package:vimo/features/shop/data/datasources/shop_gateway.dart';
import 'package:vimo/features/shop/data/repositories/shop_repository_impl.dart';
import 'package:vimo/features/shop/domain/entities/shop_models.dart';
import 'package:vimo/features/shop/domain/usecases/shop_usecases.dart';
import 'package:vimo/features/shop/presentation/manager/shop_cubit.dart';
import 'package:vimo/features/shop/presentation/screens/shop_screen.dart';

final _transparentPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAAC0lEQVR4nGNgAAIAAAUAAXpeqz8AAAAASUVORK5CYII=',
);

class _TestRobotAssets extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) {
    if (key == 'assets/shop/vimo_front.png' ||
        key == 'assets/shop/vimo_back.png') {
      return Future.value(ByteData.sublistView(_transparentPng));
    }
    return rootBundle.load(key);
  }
}

class _Gateway implements ShopGateway {
  final opened = <Uri>[];
  final copied = <String>[];
  final shares = <List<ShopReferenceImage>>[];
  final shareMessages = <String>[];
  List<ShopReferenceImage> picked = [];
  bool canOpen = true;
  int pickCalls = 0;

  @override
  Future<List<ShopReferenceImage>> pickImages() async {
    pickCalls++;
    return picked;
  }

  @override
  Future<bool> openWhatsApp(Uri uri) async {
    opened.add(uri);
    return canOpen;
  }

  @override
  Future<ShopShareOutcome> shareImages({
    required List<ShopReferenceImage> images,
    required String message,
    ShopShareAnchor? anchor,
  }) async {
    shares.add(List.of(images));
    shareMessages.add(message);
    return ShopShareOutcome.dismissed;
  }

  @override
  Future<void> copyText(String text) async => copied.add(text);
}

const _customer = ShopCustomer(
  name: 'مالك الاختبار',
  phone: '+963912345678',
  city: 'دمشق',
  address: 'عنوان تجريبي',
  note: 'ملاحظة تجريبية',
);

ShopCubit _cubit(_Gateway gateway) =>
    ShopCubit(ShopUseCases(ShopRepositoryImpl(gateway: gateway)));

Future<void> _mount(
  WidgetTester tester,
  ShopCubit cubit, {
  double width = 390,
  double textScale = 1,
  Brightness brightness = Brightness.dark,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 844);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(
    BlocProvider.value(
      value: cubit,
      child: MaterialApp(
        theme: vimoTheme(brightness),
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        builder: (context, child) => DefaultAssetBundle(
          bundle: _TestRobotAssets(),
          child: MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(textScale),
              disableAnimations: true,
            ),
            child: child!,
          ),
        ),
        home: const ShopScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String key) async {
  final control = find.byKey(ValueKey(key));
  expect(control, findsOneWidget);
  await tester.ensureVisible(control);
  await tester.pumpAndSettle();
  await tester.tap(control);
  await tester.pumpAndSettle();
}

Future<void> _enter(WidgetTester tester, String key, String value) async {
  final field = find.byKey(ValueKey(key));
  await tester.ensureVisible(field);
  await tester.enterText(field, value);
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await (FontLoader('VimoArabic')
          ..addFont(rootBundle.load('assets/fonts/NotoSansArabic-Regular.ttf'))
          ..addFont(rootBundle.load('assets/fonts/NotoSansArabic-Bold.ttf')))
        .load();
    await (FontLoader('VimoLatin')
          ..addFont(rootBundle.load('assets/fonts/NotoSans-Regular.ttf'))
          ..addFont(rootBundle.load('assets/fonts/NotoSans-Bold.ttf')))
        .load();
  });

  testWidgets(
    'three checkout stages and Back retain cart and customer fields',
    (tester) async {
      final cubit = _cubit(_Gateway());
      addTearDown(cubit.close);
      final pink = cubit.state.colors.firstWhere((c) => c.name == 'زهري');
      cubit.addItem('boots', pink, quantity: 2);
      cubit.clearFeedback();
      final originalLines = cubit.state.lines;
      await _mount(tester, cubit);

      await _tap(tester, 'shop-continue');
      expect(cubit.state.step, 1);
      await _enter(tester, 'shop-name', _customer.name);
      await _enter(tester, 'shop-phone', _customer.phone);
      await _enter(tester, 'shop-city', _customer.city);
      await _enter(tester, 'shop-address', _customer.address);
      await _enter(tester, 'shop-note', _customer.note);
      await _tap(tester, 'shop-review');
      expect(cubit.state.step, 2);
      expect(cubit.state.customer, _customer);
      expect(find.byKey(const ValueKey('shop-open-whatsapp')), findsOneWidget);

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(cubit.state.step, 1);
      final name = tester.widget<TextField>(
        find.byKey(const ValueKey('shop-name')),
      );
      expect(name.controller!.text, _customer.name);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(cubit.state.step, 0);
      expect(cubit.state.lines, originalLines);
      expect(cubit.state.customer, _customer);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('accessory colors and quantity controls keep separate variants', (
    tester,
  ) async {
    final cubit = _cubit(_Gateway());
    addTearDown(cubit.close);
    final pink = cubit.state.colors.firstWhere((c) => c.name == 'زهري');
    final black = cubit.state.colors.firstWhere((c) => c.name == 'أسود');
    await _mount(tester, cubit);

    await _tap(tester, 'shop-product-boots');
    await _tap(tester, 'shop-color-${pink.hex}');
    expect(cubit.state.preview['boots'], pink);
    await _tap(tester, 'shop-sheet-quantity-plus');
    await _tap(tester, 'shop-sheet-quantity-plus');
    await _tap(tester, 'shop-add-variant');
    await _tap(tester, 'shop-product-boots');
    await _tap(tester, 'shop-color-${black.hex}');
    expect(cubit.state.preview['boots'], black);
    await _tap(tester, 'shop-add-variant');

    final variants = cubit.state.lines.where((l) => l.productId == 'boots');
    expect(variants.length, 2);
    final pinkLine = variants.firstWhere((l) => l.color == pink);
    expect(pinkLine.quantity, 3);
    expect(variants.firstWhere((l) => l.color == black).quantity, 1);
    await _tap(tester, 'shop-quantity-${pinkLine.id}-minus');
    expect(
      cubit.state.lines.firstWhere((l) => l.id == pinkLine.id).quantity,
      2,
    );
    expect(cubit.state.lines.any((l) => l.productId == 'vimo_robot'), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'custom request and photo pick, remove, share controls stay wired',
    (tester) async {
      final gateway = _Gateway();
      final image = ShopReferenceImage(
        id: 'test-reference',
        fileName: 'reference.png',
        mimeType: 'image/png',
        bytes: _transparentPng,
      );
      gateway.picked = [image];
      final cubit = _cubit(gateway);
      addTearDown(cubit.close);
      await _mount(tester, cubit);

      await _enter(tester, 'shop-custom-request', 'حقيبة بلونين');
      expect(cubit.state.customRequest, 'حقيبة بلونين');
      await _tap(tester, 'shop-pick-images');
      expect(gateway.pickCalls, 1);
      expect(cubit.state.referenceImages.single.id, image.id);
      await _tap(tester, 'shop-remove-image-${image.id}');
      expect(cubit.state.referenceImages, isEmpty);
      await _tap(tester, 'shop-pick-images');
      expect(gateway.pickCalls, 2);

      cubit.updateCustomer(_customer);
      cubit.setStep(2);
      await tester.pumpAndSettle();
      await _tap(tester, 'shop-share-images');
      expect(gateway.shares.single.single.id, image.id);
      expect(gateway.shareMessages.single, contains('حقيبة بلونين'));
      expect(cubit.state.referenceImages.single.id, image.id);
      expect(cubit.state.customRequest, 'حقيبة بلونين');
      expect(cubit.state.lines, isNotEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'WhatsApp button hands off full order and keeps draft on return',
    (tester) async {
      final gateway = _Gateway();
      final cubit = _cubit(gateway);
      addTearDown(cubit.close);
      final black = cubit.state.colors.firstWhere((c) => c.name == 'أسود');
      cubit.addItem('boots', black, quantity: 2);
      cubit.updateCustomer(_customer);
      cubit.updateCustomRequest('فيونكة بلون خاص');
      cubit.setStep(2);
      final lines = cubit.state.lines;
      await _mount(tester, cubit);

      await _tap(tester, 'shop-open-whatsapp');
      expect(gateway.opened, hasLength(1));
      final uri = gateway.opened.single;
      expect(uri.scheme, 'https');
      expect(uri.host, 'wa.me');
      expect(uri.path, '/${ShopOrderFormatter.merchantPhone}');
      final message = uri.queryParameters['text']!;
      expect(message, contains(_customer.name));
      expect(message, contains(_customer.phone));
      expect(message, contains(_customer.city));
      expect(message, contains('حذاء'));
      expect(message, contains('أسود'));
      expect(message, contains('الكمية: 2 زوج'));
      expect(message, contains('فيونكة بلون خاص'));
      expect(cubit.state.lines, lines);
      expect(cubit.state.customer, _customer);
      expect(cubit.state.step, 2);
      expect(cubit.state.notice, contains('اضغط إرسال'));

      gateway.canOpen = false;
      await _tap(tester, 'shop-open-whatsapp');
      expect(gateway.opened, hasLength(2));
      expect(cubit.state.error, isNotEmpty);
      expect(cubit.state.lines, lines);
      expect(cubit.state.customer, _customer);
      expect(tester.takeException(), isNull);
    },
  );

  for (final brightness in [Brightness.dark, Brightness.light]) {
    testWidgets('320px / 160% text keeps checkout controls in $brightness', (
      tester,
    ) async {
      final cubit = _cubit(_Gateway());
      addTearDown(cubit.close);
      await _mount(
        tester,
        cubit,
        width: 320,
        textScale: 1.6,
        brightness: brightness,
      );
      expect(find.byKey(const ValueKey('shop-continue')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _tap(tester, 'shop-continue');
      expect(cubit.state.step, 1);
      expect(find.byKey(const ValueKey('shop-name')), findsOneWidget);
      expect(find.byKey(const ValueKey('shop-review')), findsOneWidget);
      expect(tester.takeException(), isNull);
      cubit.updateCustomer(_customer);
      await _tap(tester, 'shop-review');
      expect(cubit.state.step, 2);
      expect(find.byKey(const ValueKey('shop-open-whatsapp')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
