import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/usecases/shop_usecases.dart';
import 'shop_state.dart';

export 'shop_state.dart';

/// Local shopping session. No account or robot connection is required.
/// A platform handoff never clears the basket or claims delivery of the order.
class ShopCubit extends Cubit<ShopState> {
  ShopCubit(this.useCases)
    : super(ShopState(products: useCases.catalog, colors: useCases.colors));
  final ShopUseCases useCases;
  bool _initialized = false;
  bool get _editable => !isClosed && !state.busy;
  String get orderMessage => state.orderMessage;

  Future<void> initialize() async {
    if (_initialized || isClosed) return;
    _initialized = true;
    // Catalog is bundled with the app and is available without network access.
    emit(state.copyWith(products: useCases.catalog, colors: useCases.colors));
  }

  ShopProduct? _product(String id) {
    for (final product in state.products) {
      if (product.id == id) return product;
    }
    return null;
  }

  ShopColor _color(ShopColor value) {
    final checked = ShopValidation.color(value);
    for (final named in state.colors) {
      if (named.hex == checked.hex) return named;
    }
    return checked;
  }

  Map<String, ShopColor> _withPreview(String id, ShopColor color) {
    final result = {...state.preview};
    if (id == 'backpack') result.remove('camping_backpack');
    if (id == 'camping_backpack') result.remove('backpack');
    if (id != 'vimo_robot') result[id] = color;
    return result;
  }

  void _failure(ShopFailure failure) {
    if (!isClosed)
      emit(state.copyWith(busy: false, error: failure.message, notice: ''));
  }

  bool _validateCart() {
    try {
      ShopValidation.cart(
        lines: state.lines,
        products: state.products,
        customRequest: state.customRequest,
        images: state.referenceImages,
      );
      return true;
    } on ShopFailure catch (failure) {
      emit(
        state.copyWith(
          step: 0,
          error: failure.message,
          notice: '',
          fieldErrors: failure.code == 'invalid_custom_request'
              ? {'customRequest': failure.message}
              : {},
        ),
      );
      return false;
    }
  }

  bool _validateOrder() {
    if (!_validateCart()) return false;
    final validation = useCases.validateCustomer(state.customer);
    emit(
      state.copyWith(
        customer: validation.customer,
        fieldErrors: validation.errors,
        step: validation.valid ? state.step : 1,
        error: validation.valid ? '' : 'راجع البيانات المحددة قبل فتح واتساب.',
        notice: '',
      ),
    );
    return validation.valid;
  }

  void setStep(int step) {
    if (!_editable || step < 0 || step > 2) return;
    if (step > 0 && !_validateCart()) return;
    if (step == 2 && !_validateOrder()) return;
    emit(state.copyWith(step: step, error: '', notice: ''));
  }

  void previewColor(String productId, ShopColor color) {
    if (!_editable || _product(productId) == null || productId == 'vimo_robot')
      return;
    try {
      emit(
        state.copyWith(
          preview: _withPreview(productId, _color(color)),
          error: '',
          notice: '',
        ),
      );
    } on ShopFailure catch (failure) {
      _failure(failure);
    }
  }

  void clearPreview() {
    if (_editable) emit(state.copyWith(preview: {}, error: '', notice: ''));
  }

  void removePreview(String productId) {
    if (!_editable) return;
    final preview = {...state.preview}..remove(productId);
    emit(state.copyWith(preview: preview));
  }

  void addItem(String productId, ShopColor color, {int quantity = 1}) {
    if (!_editable) return;
    final product = _product(productId);
    if (product == null) {
      _failure(
        const ShopFailure('invalid_product', 'اختر قطعة من القائمة المتاحة.'),
      );
      return;
    }
    if (quantity < 1 || quantity > 99) {
      _failure(const ShopFailure('invalid_quantity', 'اختر كمية من 1 إلى 99.'));
      return;
    }
    try {
      final selected = product.isBase ? shopRobotColor : _color(color);
      final added = ShopCartLine(
        productId: productId,
        color: selected,
        quantity: quantity,
      );
      final lines = [...state.lines];
      final index = lines.indexWhere((line) => line.id == added.id);
      if (index >= 0) {
        final total = lines[index].quantity + quantity;
        if (total > 99)
          throw const ShopFailure(
            'invalid_quantity',
            'أقصى كمية لنفس القطعة واللون هي 99. عدّل الكمية في طلبك.',
          );
        lines[index] = lines[index].copyWith(quantity: total);
      } else {
        if (lines.length >= ShopValidation.maxCartLines)
          throw const ShopFailure(
            'too_many_variants',
            'يمكن إضافة حتى 32 اختيارًا مختلفًا إلى الطلب الواحد.',
          );
        lines.add(added);
      }
      emit(
        state.copyWith(
          lines: lines,
          preview: _withPreview(productId, selected),
          error: '',
          notice: 'أُضيفت ${product.title} إلى طلبك.',
        ),
      );
    } on ShopFailure catch (failure) {
      _failure(failure);
    }
  }

  void updateQuantity(String lineId, int quantity) {
    if (!_editable) return;
    if (quantity == 0) {
      removeItem(lineId);
      return;
    }
    if (quantity < 1 || quantity > 99) {
      _failure(const ShopFailure('invalid_quantity', 'اختر كمية من 1 إلى 99.'));
      return;
    }
    emit(
      state.copyWith(
        lines: state.lines.map(
          (line) =>
              line.id == lineId ? line.copyWith(quantity: quantity) : line,
        ),
        error: '',
        notice: '',
      ),
    );
  }

  void removeItem(String lineId) {
    if (!_editable) return;
    ShopCartLine? removed;
    for (final item in state.lines) {
      if (item.id == lineId) removed = item;
    }
    if (removed == null) return;
    final lines = state.lines.where((line) => line.id != lineId).toList();
    final preview = {...state.preview};
    if (preview[removed.productId]?.hex == removed.color.hex) {
      preview.remove(removed.productId);
      for (final remaining in lines) {
        if (remaining.productId == removed.productId)
          preview[removed.productId] = remaining.color;
      }
    }
    emit(state.copyWith(lines: lines, preview: preview, error: '', notice: ''));
  }

  void updateCustomer(ShopCustomer customer) {
    if (!_editable) return;
    emit(
      state.copyWith(
        customer: customer,
        fieldErrors: {},
        error: '',
        notice: '',
      ),
    );
  }

  void updateCustomRequest(String value) {
    if (!_editable) return;
    final error = ShopValidation.customRequest(value);
    emit(
      state.copyWith(
        customRequest: value,
        error: '',
        notice: '',
        fieldErrors: error == null ? {} : {'customRequest': error},
      ),
    );
  }

  Future<void> pickImages() async {
    if (!_editable) return;
    if (state.referenceImages.length >= ShopValidation.maxImages) {
      _failure(
        const ShopFailure(
          'too_many_images',
          'لديك 4 صور. احذف إحداها قبل إضافة صورة جديدة.',
        ),
      );
      return;
    }
    emit(state.copyWith(busy: true, error: '', notice: ''));
    try {
      final picked = await useCases.pickImages();
      if (isClosed) return;
      final combined = [...state.referenceImages, ...picked];
      ShopValidation.referenceImages(combined);
      emit(
        state.copyWith(
          referenceImages: combined,
          busy: false,
          notice: picked.isEmpty
              ? ''
              : 'الصور جاهزة محليًا. استخدم «مشاركة الصور» عند إتمام الطلب.',
        ),
      );
    } on ShopFailure catch (failure) {
      _failure(failure);
    } catch (_) {
      _failure(
        const ShopFailure(
          'pick_failed',
          'تعذّر فتح الصور. حاول اختيارها مجددًا.',
        ),
      );
    }
  }

  void removeImage(String id) {
    if (!_editable) return;
    emit(
      state.copyWith(
        referenceImages: state.referenceImages.where((image) => image.id != id),
        error: '',
        notice: '',
      ),
    );
  }

  Future<void> openWhatsApp() async {
    if (!_editable || !_validateOrder()) return;
    final message = orderMessage;
    emit(state.copyWith(busy: true, error: '', notice: ''));
    try {
      final opened = await useCases.openWhatsApp(message);
      if (isClosed) return;
      emit(
        state.copyWith(
          busy: false,
          error: opened
              ? ''
              : 'تعذّر فتح واتساب. يمكنك نسخ تفاصيل الطلب وإرسالها إلى +96348511753.',
          notice: opened
              ? 'تم فتح واتساب. راجع الرسالة واضغط إرسال. يبقى طلبك محفوظًا خلال هذه الزيارة.'
              : '',
        ),
      );
    } on ShopFailure catch (failure) {
      _failure(failure);
    } catch (_) {
      _failure(
        const ShopFailure(
          'launch_failed',
          'تعذّر فتح واتساب. انسخ تفاصيل الطلب وأرسلها إلى +96348511753.',
        ),
      );
    }
  }

  Future<void> shareImages({ShopShareAnchor? anchor}) async {
    if (!_editable || !_validateOrder()) return;
    if (state.referenceImages.isEmpty) {
      _failure(
        const ShopFailure('no_images', 'أرفق صورة أولًا ثم اختر مشاركة الصور.'),
      );
      return;
    }
    final message = orderMessage;
    final images = state.referenceImages;
    emit(state.copyWith(busy: true, error: '', notice: ''));
    try {
      final result = await useCases.shareImages(
        images: images,
        message: message,
        anchor: anchor,
      );
      if (isClosed) return;
      final notice = switch (result) {
        ShopShareOutcome.completed =>
          'انتهت نافذة المشاركة. تأكد من إرسال الصور في محادثة +96348511753؛ التطبيق لا يتحقق من وصولها.',
        ShopShareOutcome.dismissed =>
          'أُغلقت المشاركة. ما زالت صورك وطلبك هنا ويمكنك المحاولة مجددًا.',
        ShopShareOutcome.unavailable =>
          'لا يمكن التحقق من نتيجة المشاركة على هذا الجهاز. تأكد من وصول الصور في محادثة +96348511753.',
      };
      emit(state.copyWith(busy: false, notice: notice));
    } on ShopFailure catch (failure) {
      _failure(failure);
    } catch (_) {
      _failure(
        const ShopFailure(
          'share_failed',
          'تعذّرت مشاركة الصور. افتح محادثة الطلب في واتساب وأرفق صورك منها.',
        ),
      );
    }
  }

  Future<void> copyOrder() async {
    if (!_editable || !_validateOrder()) return;
    final message = orderMessage;
    emit(state.copyWith(busy: true, error: '', notice: ''));
    try {
      await useCases.copyOrder(message);
      if (!isClosed)
        emit(
          state.copyWith(
            busy: false,
            notice: 'نُسخت تفاصيل الطلب. ألصقها في محادثة +96348511753.',
          ),
        );
    } catch (_) {
      _failure(
        const ShopFailure(
          'copy_failed',
          'تعذّر نسخ الطلب. يمكنك تحديد نص الرسالة ونسخه يدويًا.',
        ),
      );
    }
  }

  void clearFeedback() {
    if (!isClosed) emit(state.copyWith(error: '', notice: ''));
  }

  /// Explicit user action only. Called by a confirmed 'new order' action.
  void resetOrder() {
    if (!_editable) return;
    emit(
      ShopState(
        products: state.products,
        colors: state.colors,
        formRevision: state.formRevision + 1,
      ),
    );
  }
}
