import 'dart:typed_data';

import '../entities/shop_models.dart';
import '../repositories/shop_repository.dart';

class ShopCustomerValidation {
  ShopCustomerValidation(this.customer, Map<String, String> errors)
    : errors = Map.unmodifiable(errors);
  final ShopCustomer customer;
  final Map<String, String> errors;
  bool get valid => errors.isEmpty;
}

abstract final class ShopValidation {
  static const maxImages = 4;
  static const maxImageBytes = 8 * 1024 * 1024;
  static const maxTotalImageBytes = 20 * 1024 * 1024;
  static const maxCartLines = 32;

  static String digits(String value) =>
      value.replaceAllMapped(RegExp('[٠-٩۰-۹]'), (match) {
        final code = match[0]!.codeUnitAt(0);
        return '${code - (code >= 0x06f0 ? 0x06f0 : 0x0660)}';
      });
  static String line(String value) =>
      value.trim().replaceAll(RegExp(r'\s+'), ' ');
  static bool hasControls(String value) => RegExp(
    r'[\x00-\x08\x0B\x0C\x0E-\x1F\x7F\u202A-\u202E\u2066-\u2069]',
  ).hasMatch(value);

  static ShopCustomer normalize(ShopCustomer value) => ShopCustomer(
    name: line(value.name),
    phone: digits(value.phone).trim().replaceAll(RegExp(r'[\s().-]'), ''),
    city: line(value.city),
    address: line(value.address),
    note: value.note.trim(),
  );

  static ShopCustomerValidation customer(ShopCustomer value) {
    final normalized = normalize(value), errors = <String, String>{};
    if (normalized.name.runes.length < 2 ||
        normalized.name.runes.length > 80 ||
        hasControls(value.name)) {
      errors['name'] = 'اكتب اسمًا من حرفين إلى 80 حرفًا.';
    }
    if (!RegExp(r'^\+?[0-9]{7,15}$').hasMatch(normalized.phone)) {
      errors['phone'] = 'اكتب رقم هاتف من 7 إلى 15 رقمًا، مع رمز البلد إن لزم.';
    }
    if (normalized.city.runes.length < 2 ||
        normalized.city.runes.length > 80 ||
        hasControls(value.city)) {
      errors['city'] = 'اكتب المدينة من حرفين إلى 80 حرفًا.';
    }
    if (normalized.address.runes.length > 240 || hasControls(value.address)) {
      errors['address'] = 'اجعل العنوان 240 حرفًا أو أقل.';
    }
    if (normalized.note.runes.length > 500 || hasControls(value.note)) {
      errors['note'] = 'اجعل الملاحظة 500 حرف أو أقل، من دون رموز تحكم.';
    }
    return ShopCustomerValidation(normalized, errors);
  }

  static String? customRequest(String value) {
    if (value.runes.length > 1000 || hasControls(value)) {
      return 'اجعل وصف الطلب الخاص 1000 حرف أو أقل، من دون رموز تحكم.';
    }
    return null;
  }

  static ShopColor color(ShopColor value) {
    if (value.argb < 0 ||
        value.argb > 0xFFFFFFFF ||
        line(value.name).isEmpty ||
        value.name.runes.length > 40 ||
        hasControls(value.name)) {
      throw const ShopFailure('invalid_color', 'اختر لونًا صالحًا للإضافة.');
    }
    return ShopColor(
      name: line(value.name),
      argb: 0xFF000000 | (value.argb & 0xFFFFFF),
    );
  }

  static void cart({
    required List<ShopCartLine> lines,
    required List<ShopProduct> products,
    required String customRequest,
    required List<ShopReferenceImage> images,
  }) {
    final error = ShopValidation.customRequest(customRequest);
    if (error != null) throw ShopFailure('invalid_custom_request', error);
    if (lines.isEmpty && customRequest.trim().isEmpty && images.isEmpty) {
      throw const ShopFailure(
        'empty_order',
        'أضف قطعة إلى طلبك أو اكتب طلبًا خاصًا وأرفق صورته.',
      );
    }
    if (lines.length > maxCartLines) {
      throw const ShopFailure(
        'too_many_variants',
        'الطلب الواحد يتسع حتى 32 اختيارًا مختلفًا. يمكنك زيادة كمية كل اختيار.',
      );
    }
    final valid = {for (final p in products) p.id: p};
    final ids = <String>{};
    for (final item in lines) {
      if (!valid.containsKey(item.productId) ||
          !ids.add(item.id) ||
          item.quantity < 1 ||
          item.quantity > 99) {
        throw const ShopFailure(
          'invalid_cart',
          'راجع القطع والكميات في طلبك. الكمية من 1 إلى 99 لكل لون.',
        );
      }
      color(item.color);
      if (valid[item.productId]!.isBase && item.color != shopRobotColor) {
        throw const ShopFailure(
          'invalid_robot_color',
          'فيمو في هذا الطلب بلونه الأبيض العاجي.',
        );
      }
    }
    referenceImages(images);
  }

  /// Signature validation is intentionally independent of file extensions.
  static String? imageMime(Uint8List bytes) {
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47 &&
        bytes[4] == 0x0D &&
        bytes[5] == 0x0A &&
        bytes[6] == 0x1A &&
        bytes[7] == 0x0A)
      return 'image/png';
    if (bytes.length >= 4 &&
        bytes[0] == 0xFF &&
        bytes[1] == 0xD8 &&
        bytes[2] == 0xFF)
      return 'image/jpeg';
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50)
      return 'image/webp';
    return null;
  }

  static void referenceImages(List<ShopReferenceImage> images) {
    if (images.length > maxImages)
      throw const ShopFailure(
        'too_many_images',
        'يمكنك إرفاق 4 صور كحد أقصى. احذف صورة قبل إضافة أخرى.',
      );
    var total = 0;
    final ids = <String>{};
    for (final image in images) {
      if (image.bytes.isEmpty || image.bytes.length > maxImageBytes) {
        throw const ShopFailure(
          'image_too_large',
          'اختر صورًا بحجم 8 ميغابايت أو أقل للصورة الواحدة.',
        );
      }
      if (image.id.isEmpty ||
          !ids.add(image.id) ||
          image.fileName.trim().isEmpty ||
          image.fileName.runes.length > 160 ||
          hasControls(image.fileName)) {
        throw const ShopFailure(
          'invalid_image',
          'تعذّر قراءة بيانات إحدى الصور. اخترها مجددًا.',
        );
      }
      final mime = imageMime(image.bytes);
      if (mime == null || image.mimeType != mime)
        throw const ShopFailure(
          'unsupported_image',
          'اختر صورة PNG أو JPG أو WebP صالحة.',
        );
      total += image.bytes.length;
    }
    if (total > maxTotalImageBytes)
      throw const ShopFailure(
        'images_too_large',
        'اجعل مجموع الصور 20 ميغابايت أو أقل.',
      );
  }
}

abstract final class ShopOrderFormatter {
  static const merchantPhone = '+963985717856';
  static const merchantDisplayPhone = '+963985717856';

  static Uri whatsAppUri(String message) =>
      Uri.https('wa.me', '/$merchantPhone', {'text': message});

  static String message({
    required List<ShopProduct> products,
    required List<ShopCartLine> lines,
    required ShopCustomer customer,
    String customRequest = '',
    List<ShopReferenceImage> images = const [],
  }) {
    final normalized = ShopValidation.normalize(customer);
    final names = {for (final p in products) p.id: p.title};
    final text = StringBuffer('طلب فيمو\n');
    text.writeln('────────────');
    text.writeln('الاسم: ${normalized.name}');
    text.writeln('الهاتف: ${normalized.phone}');
    text.writeln('المدينة: ${normalized.city}');
    if (normalized.address.isNotEmpty)
      text.writeln('العنوان: ${normalized.address}');
    text.writeln('\nالقطع المختارة:');
    if (lines.isEmpty) text.writeln('طلب خاص بدون قطع من القائمة.');
    for (var index = 0; index < lines.length; index++) {
      final item = lines[index];
      text.writeln('${index + 1}. ${names[item.productId] ?? item.productId}');
      text.writeln('   اللون: ${item.color.name} (#${item.color.hex})');
      text.writeln(
        '   الكمية: ${item.quantity}${item.productId == 'boots' ? ' زوج' : ''}',
      );
    }
    if (customRequest.trim().isNotEmpty)
      text.writeln('\nطلب خاص:\n${customRequest.trim()}');
    if (normalized.note.isNotEmpty)
      text.writeln('\nملاحظات:\n${normalized.note}');
    if (images.isNotEmpty) {
      text.writeln('\nصور مرجعية: ${images.length}');
      for (var i = 0; i < images.length; i++) {
        text.writeln('${i + 1}. ${ShopValidation.line(images[i].fileName)}');
      }
      text.writeln('سأشارك الصور المرجعية في هذه المحادثة.');
    }
    text.writeln('\nأرجو تأكيد السعر والتوفر والتفاصيل قبل اعتماد الطلب.');
    return text.toString().trimRight();
  }
}

class ShopUseCases {
  const ShopUseCases(this.repository);
  final ShopRepository repository;
  List<ShopProduct> get catalog => repository.catalog;
  List<ShopColor> get colors => repository.colors;
  ShopCustomerValidation validateCustomer(ShopCustomer customer) =>
      ShopValidation.customer(customer);
  Future<List<ShopReferenceImage>> pickImages() => repository.pickImages();
  Future<bool> openWhatsApp(String message) =>
      repository.openWhatsApp(ShopOrderFormatter.whatsAppUri(message));
  Future<ShopShareOutcome> shareImages({
    required List<ShopReferenceImage> images,
    required String message,
    ShopShareAnchor? anchor,
  }) {
    ShopValidation.referenceImages(images);
    if (images.isEmpty)
      throw const ShopFailure(
        'no_images',
        'أرفق صورة أولًا ثم اختر مشاركة الصور.',
      );
    return repository.shareImages(
      images: images,
      message: message,
      anchor: anchor,
    );
  }

  Future<void> copyOrder(String message) => repository.copyText(message);
}
