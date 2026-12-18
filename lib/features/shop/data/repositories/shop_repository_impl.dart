import '../../domain/entities/shop_models.dart';
import '../../domain/repositories/shop_repository.dart';
import '../datasources/shop_catalog.dart';
import '../datasources/shop_gateway.dart';

class ShopRepositoryImpl implements ShopRepository {
  const ShopRepositoryImpl({required this.gateway});
  final ShopGateway gateway;
  @override
  List<ShopProduct> get catalog => shopCatalog;
  @override
  List<ShopColor> get colors => shopBasicColors;
  @override
  Future<List<ShopReferenceImage>> pickImages() => gateway.pickImages();
  @override
  Future<bool> openWhatsApp(Uri uri) => gateway.openWhatsApp(uri);
  @override
  Future<ShopShareOutcome> shareImages({
    required List<ShopReferenceImage> images,
    required String message,
    ShopShareAnchor? anchor,
  }) => gateway.shareImages(images: images, message: message, anchor: anchor);
  @override
  Future<void> copyText(String text) => gateway.copyText(text);
}
