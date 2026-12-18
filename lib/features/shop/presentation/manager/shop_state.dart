import 'package:equatable/equatable.dart';

import '../../domain/entities/shop_models.dart';
import '../../domain/usecases/shop_usecases.dart';

export '../../domain/entities/shop_models.dart';

class ShopState extends Equatable {
  ShopState({
    Iterable<ShopProduct> products = const [],
    Iterable<ShopColor> colors = const [],
    Iterable<ShopCartLine>? lines,
    Map<String, ShopColor> preview = const {},
    this.customer = const ShopCustomer(),
    Iterable<ShopReferenceImage> referenceImages = const [],
    this.customRequest = '',
    this.step = 0,
    this.busy = false,
    this.error = '',
    this.notice = '',
    Map<String, String> fieldErrors = const {},
    this.formRevision = 0,
  }) : products = List.unmodifiable(products),
       colors = List.unmodifiable(colors),
       lines = List.unmodifiable(
         lines ??
             const [
               ShopCartLine(
                 productId: 'vimo_robot',
                 color: shopRobotColor,
                 quantity: 1,
               ),
             ],
       ),
       preview = Map.unmodifiable(preview),
       referenceImages = List.unmodifiable(referenceImages),
       fieldErrors = Map.unmodifiable(fieldErrors);

  final List<ShopProduct> products;
  final List<ShopColor> colors;
  final List<ShopCartLine> lines;
  final Map<String, ShopColor> preview;
  final ShopCustomer customer;
  final List<ShopReferenceImage> referenceImages;
  final String customRequest;
  final int step;
  final bool busy;
  final String error, notice;
  final Map<String, String> fieldErrors;
  final int formRevision;

  int get totalQuantity => lines.fold(0, (sum, item) => sum + item.quantity);
  List<ShopProduct> get addons =>
      products.where((p) => !p.isBase).toList(growable: false);
  String get orderMessage => ShopOrderFormatter.message(
    products: products,
    lines: lines,
    customer: customer,
    customRequest: customRequest,
    images: referenceImages,
  );

  ShopState copyWith({
    Iterable<ShopProduct>? products,
    Iterable<ShopColor>? colors,
    Iterable<ShopCartLine>? lines,
    Map<String, ShopColor>? preview,
    ShopCustomer? customer,
    Iterable<ShopReferenceImage>? referenceImages,
    String? customRequest,
    int? step,
    bool? busy,
    String? error,
    String? notice,
    Map<String, String>? fieldErrors,
    int? formRevision,
  }) => ShopState(
    products: products ?? this.products,
    colors: colors ?? this.colors,
    lines: lines ?? this.lines,
    preview: preview ?? this.preview,
    customer: customer ?? this.customer,
    referenceImages: referenceImages ?? this.referenceImages,
    customRequest: customRequest ?? this.customRequest,
    step: step ?? this.step,
    busy: busy ?? this.busy,
    error: error ?? this.error,
    notice: notice ?? this.notice,
    fieldErrors: fieldErrors ?? this.fieldErrors,
    formRevision: formRevision ?? this.formRevision,
  );

  @override
  List<Object?> get props => [
    products,
    colors,
    lines,
    preview,
    customer,
    referenceImages,
    customRequest,
    step,
    busy,
    error,
    notice,
    fieldErrors,
    formRevision,
  ];
}
