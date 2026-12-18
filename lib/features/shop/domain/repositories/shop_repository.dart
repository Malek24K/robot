import '../entities/shop_models.dart';

typedef ShopRepositoryFactory = ShopRepository Function();

abstract interface class ShopRepository {
  List<ShopProduct> get catalog;
  List<ShopColor> get colors;
  Future<List<ShopReferenceImage>> pickImages();
  Future<bool> openWhatsApp(Uri uri);
  Future<ShopShareOutcome> shareImages({
    required List<ShopReferenceImage> images,
    required String message,
    ShopShareAnchor? anchor,
  });
  Future<void> copyText(String text);
}
