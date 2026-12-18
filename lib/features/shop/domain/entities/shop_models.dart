import 'dart:typed_data';

import 'package:equatable/equatable.dart';

/// A color is a real product variant; the label is included in the order.
class ShopColor extends Equatable {
  const ShopColor({required this.name, required this.argb});
  final String name;
  final int argb;
  String get hex =>
      (argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase();
  @override
  List<Object?> get props => [name, argb];
}

const shopRobotColor = ShopColor(name: 'أبيض عاجي', argb: 0xFFF1EBDD);

class ShopProduct extends Equatable {
  const ShopProduct({
    required this.id,
    required this.title,
    required this.description,
    this.isBase = false,
  });
  final String id, title, description;
  final bool isBase;
  @override
  List<Object?> get props => [id, title, description, isBase];
}

class ShopCartLine extends Equatable {
  const ShopCartLine({
    required this.productId,
    required this.color,
    required this.quantity,
  });
  final String productId;
  final ShopColor color;
  final int quantity;
  String get id => '${productId}_${color.hex}';
  ShopCartLine copyWith({int? quantity}) => ShopCartLine(
    productId: productId,
    color: color,
    quantity: quantity ?? this.quantity,
  );
  @override
  List<Object?> get props => [productId, color, quantity];
}

class ShopCustomer extends Equatable {
  const ShopCustomer({
    this.name = '',
    this.phone = '',
    this.city = '',
    this.address = '',
    this.note = '',
  });
  final String name, phone, city, address, note;
  @override
  List<Object?> get props => [name, phone, city, address, note];
}

/// Local-only image bytes. Immutable identity avoids comparing megabytes on
/// every widget rebuild. Neither picking nor previewing uploads the image.
class ShopReferenceImage {
  ShopReferenceImage({
    required this.id,
    required this.fileName,
    required this.mimeType,
    required Uint8List bytes,
  }) : bytes = Uint8List.fromList(bytes).asUnmodifiableView();
  final String id, fileName, mimeType;
  final Uint8List bytes;
}

class ShopShareAnchor {
  const ShopShareAnchor({
    required this.x,
    required this.y,
    required this.width,
    required this.height,
  });
  final double x, y, width, height;
}

/// A platform handoff result, never confirmation of delivery to the merchant.
enum ShopShareOutcome { completed, dismissed, unavailable }

class ShopFailure implements Exception {
  const ShopFailure(this.code, this.message);
  final String code, message;
  @override
  String toString() => message;
}
