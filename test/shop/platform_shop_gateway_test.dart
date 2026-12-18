import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:share_plus/share_plus.dart';
import 'package:vimo/features/shop/data/datasources/platform_shop_gateway.dart';
import 'package:vimo/features/shop/domain/entities/shop_models.dart';

Uint8List _png([int? length]) {
  final tiny = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAIAAAD91JpzAAAAFklEQVR4nGP8+uEDAwMDEwMDAwMDAwAiKwLZnG2pdAAAAABJRU5ErkJggg==',
  );
  if (length == null) return tiny;
  final bytes = Uint8List(length);
  bytes.setRange(0, tiny.length, tiny);
  return bytes;
}

ShopReferenceImage _image() => ShopReferenceImage(
  id: 'photo',
  fileName: 'reference.png',
  mimeType: 'image/png',
  bytes: _png(),
);

Matcher _failure(String code) =>
    throwsA(isA<ShopFailure>().having((error) => error.code, 'code', code));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('cancelled system picker returns no additions', () async {
    final gateway = PlatformShopGateway(imagePicker: () async => null);
    expect(await gateway.pickImages(), isEmpty);
  });

  test(
    'reads bounded chunks and derives MIME from bytes, not filename',
    () async {
      final bytes = _png();
      final gateway = PlatformShopGateway(
        imagePicker: () async => FilePickerResult([
          PlatformFile(
            name: 'folder/فكرة.jpg',
            size: bytes.length,
            readStream: Stream.fromIterable([
              bytes.sublist(0, 5),
              bytes.sublist(5),
            ]),
          ),
        ]),
      );
      final result = await gateway.pickImages();
      expect(result.single.bytes, bytes);
      expect(result.single.mimeType, 'image/png');
      expect(result.single.fileName, 'فكرة.jpg');
    },
  );

  test('rejects oversized metadata before starting its read stream', () async {
    var read = false;
    Stream<List<int>> data() async* {
      read = true;
      yield _png();
    }

    final gateway = PlatformShopGateway(
      imagePicker: () async => FilePickerResult([
        PlatformFile(
          name: 'large.png',
          size: PlatformShopGateway.maxImageBytes + 1,
          readStream: data(),
        ),
      ]),
    );
    await expectLater(gateway.pickImages(), _failure('image_size'));
    expect(read, isFalse);
  });

  test('caps bytes even when picker size metadata is incorrect', () async {
    var cancelled = false;
    final controller = StreamController<List<int>>(
      onCancel: () => cancelled = true,
    );
    final gateway = PlatformShopGateway(
      imagePicker: () async => FilePickerResult([
        PlatformFile(name: 'large.png', size: 1, readStream: controller.stream),
      ]),
    );
    final result = gateway.pickImages();
    controller.add(Uint8List(PlatformShopGateway.maxImageBytes + 1));
    await expectLater(result, _failure('image_size'));
    expect(cancelled, isTrue);
    await controller.close();
  });

  test('rejects more than four images before reading', () async {
    final gateway = PlatformShopGateway(
      imagePicker: () async => FilePickerResult(
        List.generate(5, (_) => PlatformFile(name: 'x.png', size: 1)),
      ),
    );
    await expectLater(gateway.pickImages(), _failure('image_count'));
  });

  test('rejects aggregate declared size before reading', () async {
    final gateway = PlatformShopGateway(
      imagePicker: () async => FilePickerResult(
        List.generate(
          3,
          (_) => PlatformFile(name: 'x.png', size: 8 * 1024 * 1024),
        ),
      ),
    );
    await expectLater(gateway.pickImages(), _failure('image_total_size'));
  });

  test('rejects disguised files rather than trusting extension', () async {
    final gateway = PlatformShopGateway(
      imagePicker: () async => FilePickerResult([
        PlatformFile(name: 'photo.jpg', size: 8, bytes: Uint8List(8)),
      ]),
    );
    await expectLater(gateway.pickImages(), _failure('image_type'));
  });

  test(
    'accepts real JPEG and WebP payloads with their actual dimensions',
    () async {
      final encoded = <String, String>{
        'image/jpeg':
            '/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAgGBgcGBQgHBwcJCQgKDBQNDAsLDBkSEw8UHRofHh0aHBwgJC4nICIsIxwcKDcpLDAxNDQ0Hyc5PTgyPC4zNDL/2wBDAQkJCQwLDBgNDRgyIRwhMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjL/wAARCAACAAMDASIAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/8QAHwEAAwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL/8QAtREAAgECBAQDBAcFBAQAAQJ3AAECAxEEBSExBhJBUQdhcRMiMoEIFEKRobHBCSMzUvAVYnLRChYkNOEl8RcYGRomJygpKjU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6goOEhYaHiImKkpOUlZaXmJmaoqOkpaanqKmqsrO0tba3uLm6wsPExcbHyMnK0tPU1dbX2Nna4uPk5ebn6Onq8vP09fb3+Pn6/9oADAMBAAIRAxEAPwD3GiiikUf/2Q==',
        'image/webp':
            'UklGRigAAABXRUJQVlA4IBwAAABQAQCdASoDAAIAAUAmJaQABAAAAP78MKBLwAAA',
      };
      for (final entry in encoded.entries) {
        final bytes = base64Decode(entry.value);
        final gateway = PlatformShopGateway(
          imagePicker: () async => FilePickerResult([
            PlatformFile(name: 'photo', size: bytes.length, bytes: bytes),
          ]),
        );
        final result = await gateway.pickImages();
        expect(result.single.mimeType, entry.key);
        expect(
          result.single.bytes,
          bytes,
          reason: 'The original image is not recompressed.',
        );
      }
    },
  );

  test(
    'correct PNG signature with missing image structure is rejected',
    () async {
      final bytes = _png().sublist(0, 16);
      final gateway = PlatformShopGateway(
        imagePicker: () async => FilePickerResult([
          PlatformFile(name: 'broken.png', size: bytes.length, bytes: bytes),
        ]),
      );
      await expectLater(gateway.pickImages(), _failure('image_decode_failed'));
    },
  );

  test(
    'correct PNG metadata with corrupt compressed payload is rejected',
    () async {
      final bytes = _png();
      bytes.fillRange(41, 63, 0);
      final gateway = PlatformShopGateway(
        imagePicker: () async => FilePickerResult([
          PlatformFile(name: 'corrupt.png', size: bytes.length, bytes: bytes),
        ]),
      );
      await expectLater(gateway.pickImages(), _failure('image_decode_failed'));
    },
  );

  test(
    'real 111-byte image with a 9000-pixel axis is rejected before decode',
    () async {
      final bytes = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAIygAAAABCAIAAAA8QZISAAAANklEQVR4nO3BsQ0AAAgDIP3/2S7dvcME2CYDAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAPDBAZJ/AtdlhmgjAAAAAElFTkSuQmCC',
      );
      final gateway = PlatformShopGateway(
        imagePicker: () async => FilePickerResult([
          PlatformFile(
            name: 'compressed.png',
            size: bytes.length,
            bytes: bytes,
          ),
        ]),
      );
      await expectLater(gateway.pickImages(), _failure('image_dimensions'));
    },
  );

  test(
    'metadata over 32 megapixels is rejected before any bitmap decode',
    () async {
      final bytes = _png();
      final data = ByteData.sublistView(bytes);
      data.setUint32(16, 6000);
      data.setUint32(20, 6000);
      final gateway = PlatformShopGateway(
        imagePicker: () async => FilePickerResult([
          PlatformFile(name: 'large.png', size: bytes.length, bytes: bytes),
        ]),
      );
      await expectLater(gateway.pickImages(), _failure('image_dimensions'));
    },
  );

  test('accepts exactly 4 images, 8 MiB per image and 20 MiB total', () async {
    final sizes = [
      8 * 1024 * 1024,
      8 * 1024 * 1024,
      4 * 1024 * 1024 - _png().length,
      _png().length,
    ];
    final gateway = PlatformShopGateway(
      imagePicker: () async => FilePickerResult([
        for (final size in sizes)
          PlatformFile(name: 'bounded.png', size: size, bytes: _png(size)),
      ]),
    );
    final images = await gateway.pickImages();
    expect(images, hasLength(4));
    expect(
      images.fold<int>(0, (sum, image) => sum + image.bytes.length),
      PlatformShopGateway.maxTotalBytes,
    );
  });

  test(
    'actual total over 20 MiB is rejected despite understated metadata',
    () async {
      final sizes = [8 * 1024 * 1024, 8 * 1024 * 1024, 4 * 1024 * 1024 + 1];
      final gateway = PlatformShopGateway(
        imagePicker: () async => FilePickerResult([
          for (final size in sizes)
            PlatformFile(name: 'bounded.png', size: 1, bytes: _png(size)),
        ]),
      );
      await expectLater(gateway.pickImages(), _failure('image_total_size'));
    },
  );

  test(
    'platform picker exceptions have a recoverable Arabic explanation',
    () async {
      final gateway = PlatformShopGateway(
        imagePicker: () async => throw StateError('native channel unavailable'),
      );
      await expectLater(gateway.pickImages(), _failure('image_pick_failed'));
    },
  );

  test(
    'hands exact encoded Arabic text and recipient to external launcher',
    () async {
      Uri? captured;
      final gateway = PlatformShopGateway(
        urlOpener: (uri) async {
          captured = uri;
          return true;
        },
      );
      const message = 'طلب فيمو\nحذاء • زهري × 2\nملاحظة: لون & حجم +';
      final uri = Uri.https('wa.me', '/96348511753', {'text': message});
      expect(await gateway.openWhatsApp(uri), isTrue);
      expect(captured?.queryParameters['text'], message);
      expect(captured?.path, '/96348511753');
    },
  );

  test(
    'a false launch result stays false, no delivery acknowledgment',
    () async {
      final gateway = PlatformShopGateway(urlOpener: (_) async => false);
      expect(
        await gateway.openWhatsApp(Uri.parse('https://wa.me/96348511753')),
        isFalse,
      );
    },
  );

  test('rejects a destination changed outside the shop usecase', () async {
    var launches = 0;
    final gateway = PlatformShopGateway(
      urlOpener: (_) async {
        launches++;
        return true;
      },
    );
    await expectLater(
      gateway.openWhatsApp(Uri.parse('https://wa.me/12345678')),
      _failure('chat_link'),
    );
    expect(launches, 0);
  });

  test(
    'launcher exception offers copy fallback without exposing native error',
    () async {
      final gateway = PlatformShopGateway(
        urlOpener: (_) async => throw StateError('device private info'),
      );
      await expectLater(
        gateway.openWhatsApp(Uri.parse('https://wa.me/96348511753')),
        _failure('chat_unavailable'),
      );
    },
  );

  test(
    'shares actual file bytes plus order text with explicit iPad origin',
    () async {
      List<XFile>? capturedFiles;
      List<String>? capturedNames;
      String? capturedMessage;
      Rect? capturedOrigin;
      final gateway = PlatformShopGateway(
        fileSharer:
            (
              files, {
              required text,
              required fileNameOverrides,
              sharePositionOrigin,
            }) async {
              capturedFiles = files;
              capturedNames = fileNameOverrides;
              capturedMessage = text;
              capturedOrigin = sharePositionOrigin;
              return const ShareResult('handoff', ShareResultStatus.success);
            },
      );
      final result = await gateway.shareImages(
        images: [_image()],
        message: 'تفاصيل الطلب',
        anchor: const ShopShareAnchor(x: 20, y: 30, width: 180, height: 48),
      );
      expect(result, ShopShareOutcome.completed);
      expect(capturedFiles, hasLength(1));
      expect(await capturedFiles!.single.readAsBytes(), _png());
      expect(capturedFiles!.single.mimeType, 'image/png');
      expect(capturedNames, ['vimo_reference_1.png']);
      expect(capturedMessage, 'تفاصيل الطلب');
      expect(capturedOrigin, const Rect.fromLTWH(20, 30, 180, 48));
    },
  );

  test('cancelled and unobservable share results remain distinct', () async {
    for (final status in [
      ShareResultStatus.dismissed,
      ShareResultStatus.unavailable,
    ]) {
      final gateway = PlatformShopGateway(
        fileSharer:
            (
              _, {
              required text,
              required fileNameOverrides,
              sharePositionOrigin,
            }) async => ShareResult('', status),
      );
      final result = await gateway.shareImages(
        images: [_image()],
        message: 'طلب',
      );
      expect(
        result,
        status == ShareResultStatus.dismissed
            ? ShopShareOutcome.dismissed
            : ShopShareOutcome.unavailable,
      );
    }
  });

  test('share failures leave the source bytes intact for retry', () async {
    final image = _image();
    final gateway = PlatformShopGateway(
      fileSharer:
          (
            _, {
            required text,
            required fileNameOverrides,
            sharePositionOrigin,
          }) async => throw StateError('unsupported'),
    );
    await expectLater(
      gateway.shareImages(images: [image], message: 'طلب'),
      _failure('share_failed'),
    );
    expect(image.bytes, _png());
  });

  test('empty image sharing causes no system action', () async {
    var calls = 0;
    final gateway = PlatformShopGateway(
      fileSharer:
          (
            _, {
            required text,
            required fileNameOverrides,
            sharePositionOrigin,
          }) async {
            calls++;
            return const ShareResult('', ShareResultStatus.dismissed);
          },
    );
    expect(
      await gateway.shareImages(images: [], message: 'طلب'),
      ShopShareOutcome.dismissed,
    );
    expect(calls, 0);
  });

  test('copies exact order text through platform adapter', () async {
    String? copied;
    final gateway = PlatformShopGateway(
      textCopier: (text) async => copied = text,
    );
    await gateway.copyText('طلب فيمو\nحقيبة سوداء × 2');
    expect(copied, 'طلب فيمو\nحقيبة سوداء × 2');
  });
}
