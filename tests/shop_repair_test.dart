import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:share_plus/share_plus.dart';
import 'package:vimo/features/shop/data/datasources/platform_shop_gateway.dart';
import 'package:vimo/features/shop/data/datasources/shop_gateway.dart';
import 'package:vimo/features/shop/data/repositories/shop_repository_impl.dart';
import 'package:vimo/features/shop/domain/usecases/shop_usecases.dart';
import 'package:vimo/features/shop/presentation/manager/shop_cubit.dart';

// A small valid PNG fixture for byte-transfer tests, not a product image.
Uint8List get _png => base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+a9XcAAAAASUVORK5CYII=',
);

const _pink = ShopColor(name: 'زهري', argb: 0xFFEB8DB6);
const _black = ShopColor(name: 'أسود', argb: 0xFF292B32);
const _purple = ShopColor(name: 'بنفسجي', argb: 0xFF6959C8);
const _customer = ShopCustomer(
  name: 'عميل تجريبي',
  phone: '+963999000000',
  city: 'دمشق',
  address: 'عنوان تجريبي',
  note: 'لون خاص & مراجعة المقاس',
);

class _Gateway implements ShopGateway {
  List<ShopReferenceImage> nextImages = [];
  ShopShareOutcome shareOutcome = ShopShareOutcome.dismissed;
  bool launchResult = true;
  Completer<bool>? pendingLaunch;
  Object? launchError;
  int pickerCalls = 0, shareCalls = 0;
  final opened = <Uri>[];
  final copied = <String>[];

  @override
  Future<List<ShopReferenceImage>> pickImages() async {
    pickerCalls++;
    return nextImages;
  }

  @override
  Future<bool> openWhatsApp(Uri uri) async {
    opened.add(uri);
    if (launchError != null) throw launchError!;
    return pendingLaunch == null ? launchResult : pendingLaunch!.future;
  }

  @override
  Future<ShopShareOutcome> shareImages({
    required List<ShopReferenceImage> images,
    required String message,
    ShopShareAnchor? anchor,
  }) async {
    shareCalls++;
    return shareOutcome;
  }

  @override
  Future<void> copyText(String text) async => copied.add(text);
}

ShopCubit _cubit(ShopGateway gateway) {
  final cubit = ShopCubit(ShopUseCases(ShopRepositoryImpl(gateway: gateway)));
  addTearDown(cubit.close);
  return cubit;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'local catalog, color variants, quantities and exact WhatsApp order',
    () async {
      final gateway = _Gateway();
      final cubit = _cubit(gateway);
      await cubit.initialize();
      // Opening/catalog access performs no OS launch, picker, sharing, or account call.
      expect(gateway.opened, isEmpty);
      expect(gateway.pickerCalls, 0);
      expect(gateway.shareCalls, 0);
      cubit.addItem('boots', _pink, quantity: 2);
      cubit.addItem('boots', _pink);
      cubit.addItem('boots', _black);
      cubit.addItem('backpack', _purple);
      final boots = cubit.state.lines.where(
        (item) => item.productId == 'boots',
      );
      expect(boots.map((item) => item.quantity), orderedEquals([3, 1]));
      expect(cubit.state.preview.keys, containsAll(['boots', 'backpack']));
      cubit.updateCustomer(_customer);
      cubit.updateCustomRequest('فيونكة صغيرة مع الحقيبة');
      cubit.setStep(2);
      expect(cubit.state.step, 2);
      final expectedMessage = cubit.orderMessage;
      await cubit.openWhatsApp();
      final uri = gateway.opened.single;
      expect(uri.scheme, 'https');
      expect(uri.host, 'wa.me');
      expect(uri.path, '/96348511753');
      expect(uri.queryParameters['text'], expectedMessage);
      expect(
        expectedMessage,
        contains('حذاء\n   اللون: زهري (#EB8DB6)\n   الكمية: 3 زوج'),
      );
      expect(
        expectedMessage,
        contains('حذاء\n   اللون: أسود (#292B32)\n   الكمية: 1 زوج'),
      );
      expect(expectedMessage, contains('حقيبة\n   اللون: بنفسجي (#6959C8)'));
      expect(expectedMessage, contains(_customer.note));
      expect(expectedMessage, contains('فيونكة صغيرة مع الحقيبة'));
      expect(cubit.state.lines.length, 4);
      expect(cubit.state.notice, contains('راجع الرسالة واضغط إرسال'));
      expect(cubit.state.notice, isNot(contains('تم إرسال الطلب')));
    },
  );

  test(
    'invalid customer blocks handoff, Arabic digits normalize on valid order',
    () async {
      final gateway = _Gateway();
      final cubit = _cubit(gateway);
      cubit.updateCustomer(
        const ShopCustomer(name: 'ا', phone: 'abc', city: ''),
      );
      cubit.setStep(2);
      await cubit.openWhatsApp();
      expect(gateway.opened, isEmpty);
      expect(cubit.state.step, 1);
      expect(
        cubit.state.fieldErrors.keys,
        containsAll(['name', 'phone', 'city']),
      );
      cubit.updateCustomer(
        const ShopCustomer(
          name: 'عميل تجريبي',
          phone: '+٩٦٣ ٩٩٩ ٠٠٠ ٠٠٠',
          city: 'دمشق',
        ),
      );
      await cubit.openWhatsApp();
      expect(gateway.opened, hasLength(1));
      expect(cubit.state.customer.phone, '+963999000000');
      expect(cubit.state.fieldErrors, isEmpty);
    },
  );

  test('preview bag slot changes without losing purchased variants', () {
    final cubit = _cubit(_Gateway());
    cubit.addItem('backpack', _purple, quantity: 2);
    cubit.addItem('camping_backpack', _black);
    cubit.addItem('boots', _pink);
    expect(cubit.state.preview, contains('camping_backpack'));
    expect(cubit.state.preview, isNot(contains('backpack')));
    expect(cubit.state.preview, contains('boots'));
    expect(
      cubit.state.lines.map((item) => item.productId),
      containsAll(['backpack', 'camping_backpack', 'boots']),
    );
    final pinkLine = cubit.state.lines.firstWhere(
      (item) => item.productId == 'boots',
    );
    cubit.updateQuantity(pinkLine.id, 4);
    expect(cubit.state.lines.last.quantity, 4);
    cubit.removeItem(pinkLine.id);
    expect(
      cubit.state.lines.map((item) => item.productId),
      isNot(contains('boots')),
    );
    expect(cubit.state.preview, isNot(contains('boots')));
  });

  test(
    'cancelled photos/share and failed launch keep the complete draft',
    () async {
      final gateway = _Gateway();
      final cubit = _cubit(gateway);
      cubit.updateCustomer(_customer);
      cubit.addItem('boots', _pink, quantity: 2);
      cubit.updateCustomRequest('طلب خاص بصورة مرجعية');
      gateway.nextImages = [
        ShopReferenceImage(
          id: 'reference-1',
          fileName: 'فكرة.png',
          mimeType: 'image/png',
          bytes: _png,
        ),
      ];
      await cubit.pickImages();
      final lines = cubit.state.lines;
      final images = cubit.state.referenceImages;
      gateway.nextImages = []; // Picker cancellation.
      await cubit.pickImages();
      await cubit.shareImages();
      expect(gateway.shareCalls, 1);
      expect(cubit.state.notice, contains('أُغلقت المشاركة'));
      gateway.launchResult = false;
      await cubit.openWhatsApp();
      expect(cubit.state.error, contains('تعذّر فتح واتساب'));
      gateway.launchError = StateError('injected launch failure');
      await cubit.openWhatsApp();
      expect(cubit.state.busy, isFalse);
      expect(cubit.state.lines, orderedEquals(lines));
      expect(cubit.state.referenceImages, orderedEquals(images));
      expect(cubit.state.customer, _customer);
      expect(cubit.state.customRequest, 'طلب خاص بصورة مرجعية');
      await cubit.copyOrder();
      expect(gateway.copied.single, cubit.orderMessage);
    },
  );

  test('double tap during a pending handoff cannot launch twice', () async {
    final gateway = _Gateway()..pendingLaunch = Completer<bool>();
    final cubit = _cubit(gateway)..updateCustomer(_customer);
    final first = cubit.openWhatsApp();
    expect(cubit.state.busy, isTrue);
    await cubit.openWhatsApp();
    expect(gateway.opened, hasLength(1));
    gateway.pendingLaunch!.complete(true);
    await first;
    expect(cubit.state.busy, isFalse);
    expect(cubit.state.lines.single.productId, 'vimo_robot');
  });

  test(
    'real platform gateway routes only the exact merchant and injected effects',
    () async {
      final opened = <Uri>[];
      final copied = <String>[];
      List<XFile>? sharedFiles;
      String? sharedText;
      List<String>? names;
      Rect? shareOrigin;
      final gateway = PlatformShopGateway(
        imagePicker: () async => null,
        urlOpener: (uri) async {
          opened.add(uri);
          return true;
        },
        textCopier: (text) async {
          copied.add(text);
        },
        fileSharer:
            (
              files, {
              required text,
              required fileNameOverrides,
              sharePositionOrigin,
            }) async {
              sharedFiles = files;
              sharedText = text;
              names = fileNameOverrides;
              shareOrigin = sharePositionOrigin;
              return const ShareResult('', ShareResultStatus.dismissed);
            },
      );
      final uri = ShopOrderFormatter.whatsAppUri('طلب عربي & ملاحظة\nكمية: 2');
      expect(await gateway.openWhatsApp(uri), isTrue);
      expect(opened.single, uri);
      await expectLater(
        gateway.openWhatsApp(Uri.https('wa.me', '/19999999999')),
        throwsA(isA<ShopFailure>()),
      );
      expect(opened, hasLength(1));
      expect(await gateway.pickImages(), isEmpty);
      final image = ShopReferenceImage(
        id: 'p',
        fileName: 'مخصص.png',
        mimeType: 'image/png',
        bytes: _png,
      );
      final result = await gateway.shareImages(
        images: [image],
        message: 'التفاصيل كاملة',
        anchor: const ShopShareAnchor(x: 12, y: 40, width: 250, height: 52),
      );
      expect(result, ShopShareOutcome.dismissed);
      expect(sharedText, 'التفاصيل كاملة');
      expect(names, ['vimo_reference_1.png']);
      expect(shareOrigin, const Rect.fromLTWH(12, 40, 250, 52));
      expect(sharedFiles!.single.mimeType, 'image/png');
      expect(await sharedFiles!.single.readAsBytes(), orderedEquals(_png));
      await gateway.copyText('طلب للنسخ');
      expect(copied.single, 'طلب للنسخ');
    },
  );

  test(
    'real image gateway rejects malformed input and bounds image count',
    () async {
      var files = [
        PlatformFile(name: 'bad.png', size: 12, bytes: Uint8List(12)),
      ];
      final gateway = PlatformShopGateway(
        imagePicker: () async => FilePickerResult(files),
      );
      await expectLater(gateway.pickImages(), throwsA(isA<ShopFailure>()));
      files = List.generate(
        5,
        (index) =>
            PlatformFile(name: '$index.png', size: _png.length, bytes: _png),
      );
      await expectLater(
        gateway.pickImages(),
        throwsA(
          isA<ShopFailure>().having(
            (error) => error.code,
            'code',
            'image_count',
          ),
        ),
      );
      files = [PlatformFile(name: 'big.png', size: 8 * 1024 * 1024 + 1)];
      await expectLater(
        gateway.pickImages(),
        throwsA(
          isA<ShopFailure>().having(
            (error) => error.code,
            'code',
            'image_size',
          ),
        ),
      );
    },
  );
}
