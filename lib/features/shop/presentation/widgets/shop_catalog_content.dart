import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:vimo/core/presentation/components/pro_components.dart';
import 'package:vimo/core/theme/app_theme.dart';
import 'package:vimo/features/shop/presentation/manager/shop_cubit.dart';
import 'package:vimo/features/shop/presentation/widgets/shop_accessory_sheet.dart';
import 'package:vimo/features/shop/presentation/widgets/shop_cart_panel.dart';
import 'package:vimo/features/shop/presentation/widgets/shop_custom_request.dart';
import 'package:vimo/features/shop/presentation/widgets/shop_robot_preview.dart';
import 'package:vimo/features/shop/presentation/widgets/shop_ui_components.dart';

class ShopCatalogContent extends StatelessWidget {
  const ShopCatalogContent({super.key, required this.state});
  final ShopState state;

  @override
  Widget build(BuildContext context) {
    final p = context.vimo;
    final cubit = context.read<ShopCubit>();
    final accessories = state.products
        .where((product) => !product.isBase)
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Reveal(
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: p.primaryBright.withValues(alpha: .28)),
              gradient: LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: [Color.lerp(p.surface, p.primarySoft, .62)!, p.surface],
              ),
              boxShadow: [
                BoxShadow(
                  color: p.primary.withValues(alpha: p.isDark ? .12 : .06),
                  blurRadius: 28,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 22, 22, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.shopping_bag_outlined,
                            color: p.primaryBright,
                            size: 16,
                          ),
                          const SizedBox(width: 7),
                          Text(
                            'تشكيلة فيمو',
                            style: TextStyle(
                              color: p.primaryBright,
                              fontWeight: FontWeight.w700,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'فيمو… على ذوقك',
                        style: TextStyle(
                          fontSize: 27,
                          height: 1.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'ألوان تحبّها، وإضافات تشبهك. جرّبها معًا ثم جهّز طلبك.',
                        style: TextStyle(
                          fontSize: 12,
                          color: p.muted,
                          height: 1.8,
                        ),
                      ),
                    ],
                  ),
                ),
                ShopPreviewStage(
                  child: ShopRobotPreview(
                    key: const ValueKey('shop-combined-preview'),
                    selections: state.preview,
                    height: 310,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 7,
                        runSpacing: 6,
                        children: [
                          for (final entry in state.preview.entries)
                            InputChip(
                              key: ValueKey('shop-preview-chip-${entry.key}'),
                              avatar: ShopColorDot(
                                Color(entry.value.argb),
                                size: 17,
                              ),
                              label: Text(
                                _title(entry.key),
                                style: const TextStyle(fontSize: 11),
                              ),
                              deleteIcon: const Icon(
                                Icons.close_rounded,
                                size: 16,
                              ),
                              onDeleted: () => cubit.removePreview(entry.key),
                              tooltip: 'إزالة من المعاينة فقط',
                            ),
                        ],
                      ),
                      if (state.preview.isNotEmpty) const SizedBox(height: 7),
                      Text(
                        state.preview.isEmpty
                            ? 'اختر إضافة من الأسفل لبدء التجربة.'
                            : 'هذه معاينتك الحالية. القطع المطلوبة موجودة في قائمة طلبك أدناه.',
                        style: TextStyle(
                          fontSize: 10,
                          height: 1.7,
                          color: p.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 28),
        const ShopSectionTitle(
          'إضافات فيمو',
          subtitle:
              'افتح أي إضافة لتجربة ألوانها وتحديد الكمية. يمكنك طلب أكثر من لون للقطعة نفسها.',
        ),
        LayoutBuilder(
          builder: (context, constraints) {
            final largeText = MediaQuery.textScalerOf(context).scale(14) > 21;
            final columns = constraints.maxWidth >= 780
                ? 4
                : constraints.maxWidth >= 540
                ? 3
                : constraints.maxWidth >= 300 && !largeText
                ? 2
                : 1;
            final width = (constraints.maxWidth - (columns - 1) * 12) / columns;
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (var i = 0; i < accessories.length; i++)
                  SizedBox(
                    width: width,
                    child: _ProductCard(
                      product: accessories[i],
                      selected: state.preview[accessories[i].id],
                      count: state.lines
                          .where((line) => line.productId == accessories[i].id)
                          .fold(0, (sum, line) => sum + line.quantity),
                      onTap: () =>
                          showShopAccessorySheet(context, accessories[i]),
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 26),
        ShopCartPanel(state: state),
        const SizedBox(height: 24),
        ShopCustomRequest(state: state),
        const SizedBox(height: 18),
        Text(
          'الصور والألوان معاينة توضيحية. السعر والتوفر يُؤكَّدان عبر واتساب قبل الشراء.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 11, height: 1.8, color: p.muted),
        ),
      ],
    );
  }

  String _title(String id) {
    for (final product in state.products) {
      if (product.id == id) return product.title;
    }
    return id;
  }
}

class _ProductCard extends StatelessWidget {
  const _ProductCard({
    required this.product,
    required this.selected,
    required this.count,
    required this.onTap,
  });
  final ShopProduct product;
  final ShopColor? selected;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.vimo;
    final color = selected ?? _defaultColor(product.id);
    return PressableTile(
      key: ValueKey('shop-product-${product.id}'),
      onTap: onTap,
      border: BorderSide(
        color: count > 0
            ? p.primaryBright.withValues(alpha: .55)
            : p.primaryBright.withValues(alpha: .17),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Stack(
            children: [
              Padding(
                padding: const EdgeInsets.all(6),
                child: ShopPreviewStage(
                  compact: true,
                  child: IgnorePointer(
                    child: ShopRobotPreview(
                      selections: {product.id: color},
                      height: 148,
                      interactive: false,
                      initialRear:
                          product.id == 'backpack' ||
                          product.id == 'camping_backpack',
                    ),
                  ),
                ),
              ),
              if (count > 0)
                PositionedDirectional(
                  top: 10,
                  end: 10,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: p.primary,
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: .18),
                      ),
                    ),
                    child: Text(
                      '$count',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 2, 14, 15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  product.title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    height: 1.7,
                  ),
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'جرّب الألوان',
                        style: TextStyle(color: p.muted, fontSize: 11),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Container(
                      width: 27,
                      height: 27,
                      decoration: BoxDecoration(
                        color: p.primarySoft,
                        borderRadius: BorderRadius.circular(9),
                        border: Border.all(
                          color: p.primaryBright.withValues(alpha: .16),
                        ),
                      ),
                      child: Icon(
                        Icons.arrow_back_rounded,
                        color: p.primaryBright,
                        size: 15,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  ShopColor _defaultColor(String id) => switch (id) {
    'boots' || 'head_bow' => const ShopColor(name: 'زهري', argb: 0xFFE58BAA),
    'backpack' ||
    'camping_backpack' => const ShopColor(name: 'أخضر', argb: 0xFF7A987A),
    'headset' || 'necktie' => const ShopColor(name: 'أسود', argb: 0xFF303136),
    _ => const ShopColor(name: 'بنفسجي', argb: 0xFF6959C8),
  };
}
