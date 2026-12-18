import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:vimo/core/theme/app_theme.dart';
import 'package:vimo/features/shop/presentation/manager/shop_cubit.dart';
import 'package:vimo/features/shop/presentation/widgets/shop_robot_preview.dart';
import 'package:vimo/features/shop/presentation/widgets/shop_ui_components.dart';

Future<void> showShopAccessorySheet(
  BuildContext context,
  ShopProduct product,
) async {
  final cubit = context.read<ShopCubit>();
  final initial =
      cubit.state.preview[product.id] ??
      const ShopColor(name: 'بنفسجي', argb: 0xFF6959C8);
  cubit.previewColor(product.id, initial);
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 760),
    sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
        ? AnimationStyle.noAnimation
        : const AnimationStyle(
            duration: Duration(milliseconds: 340),
            reverseDuration: Duration(milliseconds: 240),
          ),
    builder: (_) => BlocProvider.value(
      value: cubit,
      child: ShopAccessorySheet(product: product, initial: initial),
    ),
  );
}

class ShopAccessorySheet extends StatefulWidget {
  const ShopAccessorySheet({
    super.key,
    required this.product,
    required this.initial,
  });
  final ShopProduct product;
  final ShopColor initial;
  @override
  State<ShopAccessorySheet> createState() => _ShopAccessorySheetState();
}

class _ShopAccessorySheetState extends State<ShopAccessorySheet> {
  late ShopColor _color = widget.initial;
  int _quantity = 1;

  void _choose(ShopColor color) {
    setState(() => _color = color);
    context.read<ShopCubit>().previewColor(widget.product.id, color);
  }

  Future<void> _customColor() async {
    final color = await showModalBottomSheet<ShopColor>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 600),
      builder: (_) => ShopCustomColorPicker(initial: _color),
    );
    if (color != null && mounted) _choose(color);
  }

  void _add() {
    final cubit = context.read<ShopCubit>();
    cubit.addItem(widget.product.id, _color, quantity: _quantity);
    if (cubit.state.error.isNotEmpty) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => BlocBuilder<ShopCubit, ShopState>(
    builder: (context, state) {
      final p = context.vimo;
      return ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .91,
        ),
        child: SingleChildScrollView(
          key: const ValueKey('shop-accessory-scroll'),
          padding: EdgeInsets.fromLTRB(
            20,
            0,
            20,
            22 + MediaQuery.paddingOf(context).bottom,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    margin: const EdgeInsetsDirectional.only(end: 12),
                    decoration: BoxDecoration(
                      color: p.primarySoft,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: p.primaryBright.withValues(alpha: .22),
                      ),
                    ),
                    child: Icon(
                      shopProductIcon(widget.product.id),
                      color: p.primaryBright,
                      size: 22,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      widget.product.title,
                      style: const TextStyle(
                        fontSize: 23,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton.filledTonal(
                    tooltip: 'إغلاق المعاينة',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              Text(
                widget.product.description,
                style: TextStyle(color: p.muted, height: 1.7, fontSize: 12),
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: ShopPreviewStage(
                  child: ShopRobotPreview(
                    selections: state.preview,
                    height: 250,
                    initialRear:
                        widget.product.id == 'backpack' ||
                        widget.product.id == 'camping_backpack',
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: p.surfaceAlt.withValues(alpha: .6),
                  borderRadius: BorderRadius.circular(17),
                  border: Border.all(color: p.line),
                ),
                child: Row(
                  children: [
                    ShopColorDot(Color(_color.argb), size: 23),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'اللون: ${_color.name}',
                        key: const ValueKey('shop-selected-color'),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 15),
              Wrap(
                spacing: 8,
                runSpacing: 12,
                children: [
                  for (final color in state.colors)
                    SizedBox(
                      width: 63,
                      child: Semantics(
                        button: true,
                        selected: _color.argb == color.argb,
                        label: 'لون ${color.name}',
                        child: InkWell(
                          key: ValueKey('shop-color-${color.hex}'),
                          onTap: () => _choose(color),
                          borderRadius: BorderRadius.circular(15),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: 5,
                              horizontal: 2,
                            ),
                            child: Column(
                              children: [
                                AnimatedContainer(
                                  duration:
                                      MediaQuery.disableAnimationsOf(context)
                                      ? Duration.zero
                                      : const Duration(milliseconds: 180),
                                  padding: const EdgeInsets.all(4),
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: _color.argb == color.argb
                                          ? p.primaryBright
                                          : Colors.transparent,
                                      width: 2,
                                    ),
                                  ),
                                  child: ShopColorDot(
                                    Color(color.argb),
                                    size: 31,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  color.name,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: _color.argb == color.argb
                                        ? p.primaryBright
                                        : p.muted,
                                    fontWeight: _color.argb == color.argb
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                key: const ValueKey('shop-custom-color'),
                onPressed: _customColor,
                icon: const Icon(Icons.palette_outlined),
                label: const Text('اختَر درجة لون خاصة'),
              ),
              const SizedBox(height: 14),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 10,
                children: [
                  Text(
                    widget.product.id == 'boots' ? 'عدد الأزواج' : 'الكمية',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  ShopQuantityControl(
                    prefix: 'shop-sheet-quantity',
                    value: _quantity,
                    onChanged: (value) => setState(() => _quantity = value),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (state.error.isNotEmpty) ...[
                Text(
                  state.error,
                  style: TextStyle(color: p.error, height: 1.7),
                ),
                const SizedBox(height: 10),
              ],
              ShopPrimaryButton(
                key: const ValueKey('shop-add-variant'),
                label: 'أضف إلى طلبك',
                icon: Icons.add_shopping_cart_rounded,
                onPressed: _add,
              ),
              const SizedBox(height: 10),
              Text(
                'جرّب القطعة مع إضافاتك. تُضاف للطلب عند الضغط على الزر فقط.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11, height: 1.7, color: p.muted),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class ShopCustomColorPicker extends StatefulWidget {
  const ShopCustomColorPicker({super.key, required this.initial});
  final ShopColor initial;
  @override
  State<ShopCustomColorPicker> createState() => _ShopCustomColorPickerState();
}

class _ShopCustomColorPickerState extends State<ShopCustomColorPicker> {
  late HSVColor _color = HSVColor.fromColor(Color(widget.initial.argb));

  @override
  Widget build(BuildContext context) {
    final p = context.vimo;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        24,
        0,
        24,
        24 + MediaQuery.paddingOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ShopSectionTitle(
            'لون على ذوقك',
            subtitle: 'حرّك المؤشرات حتى تصل إلى الدرجة التي تريدها.',
          ),
          AnimatedContainer(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 100),
            height: 100,
            decoration: BoxDecoration(
              color: _color.toColor(),
              borderRadius: BorderRadius.circular(23),
              border: Border.all(color: p.line),
            ),
          ),
          const SizedBox(height: 18),
          _slider(
            'درجة اللون',
            _color.hue / 360,
            (v) => _color = _color.withHue(v * 360),
            key: 'shop-hue-slider',
          ),
          _slider(
            'تشبّع اللون',
            _color.saturation,
            (v) => _color = _color.withSaturation(v),
            key: 'shop-saturation-slider',
          ),
          _slider(
            'سطوع اللون',
            _color.value,
            (v) => _color = _color.withValue(v),
            key: 'shop-brightness-slider',
          ),
          const SizedBox(height: 16),
          ShopPrimaryButton(
            key: const ValueKey('shop-apply-color'),
            label: 'اعتماد هذا اللون',
            icon: Icons.check_rounded,
            onPressed: () => Navigator.of(context).pop(
              ShopColor(name: 'لون مخصص', argb: _color.toColor().toARGB32()),
            ),
          ),
        ],
      ),
    );
  }

  Widget _slider(
    String label,
    double value,
    ValueChanged<double> change, {
    required String key,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
      Slider(
        key: ValueKey(key),
        value: value.clamp(0, 1),
        semanticFormatterCallback: (v) => '${(v * 100).round()} بالمئة',
        onChanged: (v) => setState(() => change(v)),
      ),
    ],
  );
}
