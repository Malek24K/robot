import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:vimo/features/shop/data/datasources/shop_gateway.dart';
import 'package:vimo/features/shop/data/models/shop_order_model.dart';
import 'package:vimo/features/shop/data/repositories/shop_repository_impl.dart';
import 'package:vimo/features/shop/domain/usecases/shop_usecases.dart';
import 'package:vimo/features/shop/presentation/manager/shop_cubit.dart';

const _customer = ShopCustomer(
  name: 'ليان أحمد',
  phone: '+963912345678',
  city: 'دمشق',
  address: 'المزة',
  note: 'التواصل مساءً',
);
const _pink = ShopColor(name: 'زهري', argb: 0xFFEB8DB6);
const _black = ShopColor(name: 'أسود', argb: 0xFF292B32);
const _custom = ShopColor(name: 'لون مخصص', argb: 0xFFA16F90);

ShopReferenceImage _image(String id, {int? size, String mime = 'image/png'}) {
  final png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jCuoAAAAASUVORK5CYII=',
  );
  final bytes = size == null
      ? png
      : (Uint8List(size)..setRange(0, png.length, png));
  return ShopReferenceImage(
    id: id,
    fileName: '$id.png',
    mimeType: mime,
    bytes: bytes,
  );
}

class _Gateway implements ShopGateway {
  List<ShopReferenceImage> images = [];
  final launches = <Uri>[];
  final shares =
      <
        ({
          List<ShopReferenceImage> images,
          String message,
          ShopShareAnchor? anchor,
        })
      >[];
  final copies = <String>[];
  Future<List<ShopReferenceImage>> Function()? onPick;
  Future<bool> Function(Uri)? onLaunch;
  Future<ShopShareOutcome> Function()? onShare;
  bool launchResult = true;
  ShopShareOutcome shareResult = ShopShareOutcome.completed;
  int pickCount = 0;
  @override
  Future<List<ShopReferenceImage>> pickImages() async {
    pickCount++;
    return await (onPick?.call() ?? Future.value(images));
  }

  @override
  Future<bool> openWhatsApp(Uri uri) async {
    launches.add(uri);
    return await (onLaunch?.call(uri) ?? Future.value(launchResult));
  }

  @override
  Future<ShopShareOutcome> shareImages({
    required List<ShopReferenceImage> images,
    required String message,
    ShopShareAnchor? anchor,
  }) async {
    shares.add((images: images, message: message, anchor: anchor));
    return await (onShare?.call() ?? Future.value(shareResult));
  }

  @override
  Future<void> copyText(String text) async => copies.add(text);
}

void main() {
  late _Gateway gateway;
  late ShopCubit cubit;
  setUp(() {
    gateway = _Gateway();
    cubit = ShopCubit(ShopUseCases(ShopRepositoryImpl(gateway: gateway)));
  });
  tearDown(() async {
    if (!cubit.isClosed) await cubit.close();
  });

  group('catalog and local basket', () {
    test(
      'eight generic categories and16 named colors load without login or network',
      () async {
        await cubit.initialize();
        expect(cubit.state.products.map((p) => p.id), [
          'vimo_robot',
          'headset',
          'camping_backpack',
          'backpack',
          'phone_holder',
          'head_bow',
          'necktie',
          'boots',
        ]);
        expect(cubit.state.colors, hasLength(16));
        expect(
          cubit.state.products.singleWhere((p) => p.id == 'boots').title,
          'حذاء',
        );
        expect(
          cubit.state.products
              .singleWhere((p) => p.id == 'headset')
              .description,
          contains('لا تحتوي على سماعات'),
        );
        expect(
          cubit.state.lines.single,
          const ShopCartLine(
            productId: 'vimo_robot',
            color: shopRobotColor,
            quantity: 1,
          ),
        );
        expect(gateway.launches, isEmpty);
        expect(gateway.shares, isEmpty);
      },
    );

    test(
      'same color merges quantities while another color remains an independent line',
      () {
        cubit.addItem('boots', _pink, quantity: 2);
        cubit.addItem('boots', _black, quantity: 1);
        cubit.addItem('boots', _pink, quantity: 3);
        final boots = cubit.state.lines
            .where((line) => line.productId == 'boots')
            .toList();
        expect(boots, hasLength(2));
        expect(boots.first.quantity, 5);
        expect(boots.last.quantity, 1);
        expect(cubit.state.totalQuantity, 7);
        expect(cubit.state.preview['boots'], _pink);
      },
    );

    test(
      'combined preview supports different pieces independently and preserves order variants',
      () {
        cubit.addItem('boots', _pink);
        cubit.addItem('backpack', _black);
        cubit.addItem('headset', _custom);
        cubit.addItem('head_bow', _pink);
        cubit.addItem('necktie', _black);
        cubit.addItem('phone_holder', _custom);
        expect(
          cubit.state.preview.keys,
          containsAll([
            'boots',
            'backpack',
            'headset',
            'head_bow',
            'necktie',
            'phone_holder',
          ]),
        );
        cubit.previewColor('boots', _black);
        expect(
          cubit.state.lines
              .singleWhere((line) => line.productId == 'boots')
              .color,
          _pink,
        );
        expect(cubit.state.preview['boots'], _black);
      },
    );

    test(
      'only one backpack occupies preview slot while both may be purchased',
      () {
        cubit.addItem('backpack', _pink);
        cubit.addItem('camping_backpack', _black);
        expect(cubit.state.preview.containsKey('backpack'), isFalse);
        expect(cubit.state.preview['camping_backpack'], _black);
        expect(
          cubit.state.lines.map((line) => line.productId),
          containsAll(['backpack', 'camping_backpack']),
        );
        cubit.previewColor('backpack', _custom);
        expect(cubit.state.preview.containsKey('camping_backpack'), isFalse);
      },
    );

    test('preview can be cleared without deleting ordered pieces', () {
      cubit.addItem('boots', _pink, quantity: 2);
      final lines = cubit.state.lines;
      cubit.clearPreview();
      expect(cubit.state.preview, isEmpty);
      expect(cubit.state.lines, lines);
    });

    test('quantity edits and removals affect the selected variant only', () {
      cubit.addItem('boots', _pink);
      cubit.addItem('boots', _black);
      final pink = cubit.state.lines.singleWhere((line) => line.color == _pink);
      final black = cubit.state.lines.singleWhere(
        (line) => line.color == _black,
      );
      cubit.updateQuantity(pink.id, 7);
      cubit.updateQuantity(black.id, 0);
      expect(
        cubit.state.lines
            .singleWhere((line) => line.productId == 'boots')
            .quantity,
        7,
      );
      expect(cubit.state.preview['boots'], _pink);
      cubit.removeItem(pink.id);
      expect(cubit.state.preview.containsKey('boots'), isFalse);
    });

    test(
      'invalid or excessive quantities and unknown products do not mutate the basket',
      () {
        cubit.addItem('boots', _pink, quantity: 99);
        final lines = cubit.state.lines;
        cubit.addItem('boots', _pink);
        expect(cubit.state.lines, lines);
        expect(cubit.state.error, contains('99'));
        cubit.addItem('unlisted', _pink);
        cubit.updateQuantity(lines.last.id, -2);
        expect(cubit.state.lines, lines);
      },
    );

    test(
      'any opaque custom RGB can be used and known palette colors canonicalize names',
      () {
        cubit.addItem('boots', _custom);
        cubit.addItem(
          'backpack',
          const ShopColor(name: 'custom black', argb: 0x10292B32),
        );
        expect(cubit.state.lines.last.color, _black);
        expect(cubit.state.lines[1].color.hex, 'A16F90');
        cubit.addItem('head_bow', const ShopColor(name: 'bad', argb: -1));
        expect(cubit.state.lines, hasLength(3));
      },
    );

    test(
      'robot uses fixed original color and is optional for accessories-only orders',
      () {
        cubit.addItem('vimo_robot', _pink);
        expect(cubit.state.lines.single.color, shopRobotColor);
        cubit.removeItem(cubit.state.lines.single.id);
        cubit.addItem('boots', _pink);
        cubit.setStep(1);
        expect(cubit.state.step, 1);
        expect(cubit.state.lines.single.productId, 'boots');
      },
    );

    test(
      'empty cart requires products or a custom request, but custom-only is supported',
      () {
        cubit.removeItem(cubit.state.lines.single.id);
        cubit.setStep(1);
        expect(cubit.state.step, 0);
        expect(cubit.state.error, isNotEmpty);
        cubit.updateCustomRequest('أريد قطعة خاصة حسب الصورة');
        cubit.setStep(1);
        expect(cubit.state.step, 1);
      },
    );

    test(
      'repeated initialization preserves customer and basket across route openings',
      () async {
        await cubit.initialize();
        cubit.addItem('boots', _black, quantity: 2);
        cubit.updateCustomer(_customer);
        await cubit.initialize();
        expect(cubit.state.totalQuantity, 3);
        expect(cubit.state.customer, _customer);
      },
    );

    test('collections and photo bytes are immutable state snapshots', () {
      expect(() => cubit.state.lines.clear(), throwsUnsupportedError);
      expect(
        () => cubit.state.preview['boots'] = _pink,
        throwsUnsupportedError,
      );
      final bytes = Uint8List.fromList([1, 2, 3]);
      final image = ShopReferenceImage(
        id: 'x',
        fileName: 'x.png',
        mimeType: 'image/png',
        bytes: bytes,
      );
      bytes[0] = 9;
      expect(image.bytes.first, 1);
      expect(() => image.bytes[0] = 5, throwsUnsupportedError);
    });
  });

  group('customer and WhatsApp order', () {
    test(
      'normalizes Arabic and Persian digits without losing leading zero',
      () {
        final validation = ShopValidation.customer(
          const ShopCustomer(
            name: ' ليان  أحمد ',
            phone: '٠٩۳۴-۵۶۷-۸۹۰',
            city: ' دمشق ',
            address: 'المزة\nشارع أول',
            note: ' مساءً ',
          ),
        );
        expect(validation.valid, isTrue);
        expect(validation.customer.phone, '0934567890');
        expect(validation.customer.name, 'ليان أحمد');
        expect(validation.customer.address, 'المزة شارع أول');
        expect(validation.customer.note, 'مساءً');
      },
    );

    test(
      'invalid fields block review and handoff with field-specific feedback',
      () async {
        cubit.setStep(2);
        expect(cubit.state.step, 1);
        expect(
          cubit.state.fieldErrors.keys,
          containsAll(['name', 'phone', 'city']),
        );
        await cubit.openWhatsApp();
        expect(gateway.launches, isEmpty);
        cubit.updateCustomer(_customer);
        cubit.setStep(2);
        expect(cubit.state.step, 2);
        expect(cubit.state.fieldErrors, isEmpty);
      },
    );

    test(
      'overlong user input is retained and flagged rather than silently truncated',
      () async {
        final note = List.filled(501, 'س').join();
        cubit.updateCustomer(
          ShopCustomer(
            name: _customer.name,
            phone: _customer.phone,
            city: _customer.city,
            note: note,
          ),
        );
        cubit.setStep(2);
        expect(cubit.state.customer.note, note);
        expect(cubit.state.fieldErrors['note'], isNotEmpty);
        final request = List.filled(1001, 'س').join();
        cubit.updateCustomRequest(request);
        await cubit.openWhatsApp();
        expect(cubit.state.customRequest, request);
        expect(gateway.launches, isEmpty);
      },
    );

    test(
      'hidden control characters cannot inject direction changes into order fields',
      () {
        final validation = ShopValidation.customer(
          const ShopCustomer(
            name: 'أحمد\u202E',
            phone: '12345678',
            city: 'دمشق',
          ),
        );
        expect(validation.valid, isFalse);
        expect(validation.errors, contains('name'));
        expect(ShopValidation.customRequest('وصف\u0000'), isNotNull);
      },
    );

    test(
      'exact merchant URI roundtrips multiline Arabic, symbols and Unicode',
      () async {
        cubit.updateCustomer(_customer);
        cubit.addItem('boots', _pink, quantity: 2);
        cubit.addItem('boots', _black);
        cubit.addItem('backpack', _custom, quantity: 3);
        cubit.updateCustomRequest(
          'أريد لونًا بين الزهري والبنفسجي & شكل + مختلف؟',
        );
        await cubit.openWhatsApp();
        final uri = gateway.launches.single;
        expect(uri.scheme, 'https');
        expect(uri.host, 'wa.me');
        expect(uri.path, '/96348511753');
        expect(uri.queryParameters['text'], cubit.orderMessage);
        expect(
          cubit.orderMessage,
          contains('حذاء\n   اللون: زهري (#EB8DB6)\n   الكمية: 2 زوج'),
        );
        expect(cubit.orderMessage, contains('حذاء\n   اللون: أسود (#292B32)'));
        expect(
          cubit.orderMessage,
          contains('حقيبة\n   اللون: لون مخصص (#A16F90)\n   الكمية: 3'),
        );
        expect(cubit.orderMessage, contains('الهاتف: +963912345678'));
        expect(cubit.orderMessage, contains('العنوان: المزة'));
        expect(cubit.orderMessage, contains('تأكيد السعر والتوفر'));
      },
    );

    test(
      'data transport model uses same exact message and recipient as the UI',
      () {
        cubit.updateCustomer(_customer);
        final model = ShopOrderModel(
          products: cubit.state.products,
          lines: cubit.state.lines,
          customer: cubit.state.customer,
        );
        expect(model.message, cubit.state.orderMessage);
        expect(model.uri.queryParameters['text'], model.message);
        expect(model.uri.path, '/96348511753');
      },
    );

    test(
      'successful launch does not claim send or erase the editable draft',
      () async {
        cubit.updateCustomer(_customer);
        cubit.addItem('boots', _pink, quantity: 2);
        final before = cubit.state.lines;
        await cubit.openWhatsApp();
        expect(cubit.state.notice, contains('راجع الرسالة واضغط إرسال'));
        expect(cubit.state.notice, isNot(contains('تم إرسال الطلب')));
        expect(cubit.state.lines, before);
        expect(cubit.state.customer, _customer);
        expect(cubit.state.busy, isFalse);
      },
    );

    test('launch failure retains draft and provides copy fallback', () async {
      cubit.updateCustomer(_customer);
      gateway.launchResult = false;
      await cubit.openWhatsApp();
      expect(cubit.state.error, contains('نسخ'));
      expect(cubit.state.customer, _customer);
      await cubit.copyOrder();
      expect(gateway.copies.single, cubit.orderMessage);
      expect(cubit.state.notice, contains('+96348511753'));
    });

    test(
      'double tap cannot launch duplicate concurrent external handoffs',
      () async {
        final pending = Completer<bool>();
        gateway.onLaunch = (_) => pending.future;
        cubit.updateCustomer(_customer);
        final first = cubit.openWhatsApp();
        final second = cubit.openWhatsApp();
        cubit.addItem('boots', _pink);
        expect(gateway.launches, hasLength(1));
        expect(cubit.state.lines, hasLength(1));
        pending.complete(true);
        await Future.wait([first, second]);
        expect(cubit.state.busy, isFalse);
      },
    );

    test(
      'late platform result after disposal does not emit or throw',
      () async {
        final pending = Completer<bool>();
        gateway.onLaunch = (_) => pending.future;
        cubit.updateCustomer(_customer);
        final launch = cubit.openWhatsApp();
        await cubit.close();
        pending.complete(true);
        await expectLater(launch, completes);
      },
    );

    test(
      'only explicit new-order action resets contact information and basket',
      () async {
        cubit.updateCustomer(_customer);
        cubit.addItem('boots', _pink);
        cubit.updateCustomRequest('طلب خاص');
        gateway.images = [_image('reference')];
        await cubit.pickImages();
        cubit.resetOrder();
        expect(cubit.state.customer, const ShopCustomer());
        expect(cubit.state.lines.single.productId, 'vimo_robot');
        expect(cubit.state.referenceImages, isEmpty);
        expect(cubit.state.customRequest, '');
        expect(cubit.state.formRevision, 1);
      },
    );
  });

  group('local image selection and sharing', () {
    test(
      'picked images stay local until explicit sharing and appear in formatted order',
      () async {
        gateway.images = [_image('custom-bow'), _image('reference-bag')];
        await cubit.pickImages();
        expect(cubit.state.referenceImages, hasLength(2));
        expect(gateway.shares, isEmpty);
        expect(gateway.launches, isEmpty);
        expect(cubit.orderMessage, contains('صور مرجعية: 2'));
        expect(cubit.orderMessage, contains('custom-bow.png'));
        expect(
          cubit.orderMessage,
          contains('سأشارك الصور المرجعية في هذه المحادثة'),
        );
      },
    );

    test(
      'cancelled picker preserves selected images and all draft choices',
      () async {
        gateway.images = [_image('first')];
        await cubit.pickImages();
        final image = cubit.state.referenceImages.single;
        gateway.images = [];
        await cubit.pickImages();
        expect(identical(cubit.state.referenceImages.single, image), isTrue);
        expect(cubit.state.busy, isFalse);
        expect(cubit.state.error, isEmpty);
      },
    );

    test('invalid signature or MIME fails without partial selection', () async {
      gateway.images = [
        _image('valid'),
        ShopReferenceImage(
          id: 'bad',
          fileName: 'bad.png',
          mimeType: 'image/png',
          bytes: Uint8List.fromList([1, 2, 3, 4]),
        ),
      ];
      await cubit.pickImages();
      expect(cubit.state.referenceImages, isEmpty);
      expect(cubit.state.error, contains('صالحة'));
      gateway.images = [_image('wrongmime', mime: 'image/jpeg')];
      await cubit.pickImages();
      expect(cubit.state.referenceImages, isEmpty);
    });

    test('PNG JPEG WebP recognized independently of file extension', () {
      expect(
        ShopValidation.imageMime(Uint8List.fromList([0xff, 0xd8, 0xff, 0xe0])),
        'image/jpeg',
      );
      expect(
        ShopValidation.imageMime(
          Uint8List.fromList([82, 73, 70, 70, 0, 0, 0, 0, 87, 69, 66, 80]),
        ),
        'image/webp',
      );
      expect(ShopValidation.imageMime(_image('png').bytes), 'image/png');
      expect(ShopValidation.imageMime(Uint8List(12)), isNull);
    });

    test(
      'at most four pictures can be selected, including earlier selections',
      () async {
        gateway.images = [_image('one'), _image('two')];
        await cubit.pickImages();
        gateway.images = [_image('three'), _image('four'), _image('five')];
        await cubit.pickImages();
        expect(cubit.state.referenceImages, hasLength(2));
        expect(cubit.state.error, contains('4'));
        gateway.images = [_image('three'), _image('four')];
        await cubit.pickImages();
        await cubit.pickImages();
        expect(gateway.pickCount, 3);
        expect(cubit.state.referenceImages, hasLength(4));
      },
    );

    test('oversize image is rejected before mutating state', () async {
      gateway.images = [
        _image('large', size: ShopValidation.maxImageBytes + 1),
      ];
      await cubit.pickImages();
      expect(cubit.state.referenceImages, isEmpty);
      expect(cubit.state.error, contains('8'));
    });

    test(
      'combined photos enforce20MB even when individual images are smaller than8MB',
      () async {
        gateway.images = [
          _image('one', size: 7 * 1024 * 1024),
          _image('two', size: 7 * 1024 * 1024),
          _image('three', size: 7 * 1024 * 1024),
        ];
        await cubit.pickImages();
        expect(cubit.state.referenceImages, isEmpty);
        expect(cubit.state.error, contains('20'));
      },
    );

    test(
      'reference can be removed before checkout without affecting basket',
      () async {
        gateway.images = [_image('one'), _image('two')];
        await cubit.pickImages();
        cubit.removeImage('one');
        expect(cubit.state.referenceImages.single.id, 'two');
        expect(cubit.state.lines.single.productId, 'vimo_robot');
      },
    );

    test(
      'share passes actual selected files, full details and tablet anchor',
      () async {
        gateway.images = [_image('one'), _image('two')];
        cubit.updateCustomer(_customer);
        await cubit.pickImages();
        const anchor = ShopShareAnchor(x: 15, y: 20, width: 40, height: 50);
        await cubit.shareImages(anchor: anchor);
        final request = gateway.shares.single;
        expect(request.images, cubit.state.referenceImages);
        expect(request.message, cubit.orderMessage);
        expect(request.anchor, anchor);
        expect(cubit.state.notice, contains('لا يتحقق من وصولها'));
        expect(cubit.state.referenceImages, hasLength(2));
      },
    );

    test(
      'cancelled share keeps images and explains that user may retry',
      () async {
        gateway.images = [_image('one')];
        gateway.shareResult = ShopShareOutcome.dismissed;
        cubit.updateCustomer(_customer);
        await cubit.pickImages();
        await cubit.shareImages();
        expect(cubit.state.notice, contains('أُغلقت المشاركة'));
        expect(cubit.state.referenceImages, hasLength(1));
        expect(cubit.state.customer, _customer);
      },
    );

    test('unknown share result never claims delivery', () async {
      gateway.images = [_image('one')];
      gateway.shareResult = ShopShareOutcome.unavailable;
      cubit.updateCustomer(_customer);
      await cubit.pickImages();
      await cubit.shareImages();
      expect(cubit.state.notice, contains('لا يمكن التحقق'));
      expect(cubit.state.notice, isNot(contains('تم إرسال')));
    });

    test(
      'picker failure and share failure leave existing choices intact',
      () async {
        gateway.images = [_image('one')];
        cubit.updateCustomer(_customer);
        await cubit.pickImages();
        gateway.onPick = () => Future.error(StateError('plugin failure'));
        await cubit.pickImages();
        expect(cubit.state.referenceImages, hasLength(1));
        gateway.onShare = () => Future.error(StateError('plugin failure'));
        await cubit.shareImages();
        expect(cubit.state.referenceImages, hasLength(1));
        expect(cubit.state.customer, _customer);
        expect(cubit.state.busy, isFalse);
        expect(cubit.state.error, isNotEmpty);
      },
    );

    test(
      'sharing without images never launches a platform share action',
      () async {
        cubit.updateCustomer(_customer);
        await cubit.shareImages();
        expect(gateway.shares, isEmpty);
        expect(cubit.state.error, contains('أرفق صورة'));
      },
    );
  });
}
