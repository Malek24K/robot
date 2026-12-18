import '../../domain/entities/shop_models.dart';

/// OS capabilities only. Catalog, cart, order validation and formatting do not
/// depend on Flutter plugins or a cloud account.
abstract interface class ShopGateway {
  Future<List<ShopReferenceImage>> pickImages();
  Future<bool> openWhatsApp(Uri uri);
  Future<ShopShareOutcome> shareImages({
    required List<ShopReferenceImage> images,
    required String message,
    ShopShareAnchor? anchor,
  });
  Future<void> copyText(String text);
}
