import '../../domain/entities/shop_models.dart';
import '../../domain/usecases/shop_usecases.dart';

/// Transport projection for a WhatsApp draft. It is not a confirmed order,
/// cloud document, payment, stock reservation or server-generated receipt.
class ShopOrderModel {
  ShopOrderModel({
    required List<ShopProduct> products,
    required List<ShopCartLine> lines,
    required ShopCustomer customer,
    String customRequest = '',
    List<ShopReferenceImage> images = const [],
  }) : message = ShopOrderFormatter.message(
         products: products,
         lines: lines,
         customer: customer,
         customRequest: customRequest,
         images: images,
       );
  final String message;
  Uri get uri => ShopOrderFormatter.whatsAppUri(message);
}
