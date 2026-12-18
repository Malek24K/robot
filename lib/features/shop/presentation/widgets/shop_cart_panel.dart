import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:vimo/core/presentation/components/pro_components.dart';
import 'package:vimo/core/theme/app_theme.dart';
import 'package:vimo/features/shop/presentation/manager/shop_cubit.dart';
import 'package:vimo/features/shop/presentation/widgets/shop_ui_components.dart';

class ShopCartPanel extends StatelessWidget {
  const ShopCartPanel({super.key, required this.state, this.editable = true});
  final ShopState state;
  final bool editable;

  @override
  Widget build(BuildContext context) {
    final p = context.vimo;
    final cubit = context.read<ShopCubit>();
    return ProSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ShopSectionTitle(
            'قطع طلبك',
            subtitle:
                '${state.totalQuantity} قطعة · كل لون وكمية محفوظان بشكل مستقل',
          ),
          if (state.lines.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(
                'أضف فيمو أو أي إضافة، أو اكتب طلبًا خاصًا في الأسفل.',
                style: TextStyle(color: p.muted, height: 1.8),
              ),
            ),
          for (var i = 0; i < state.lines.length; i++) ...[
            _line(context, state.lines[i]),
            if (i < state.lines.length - 1)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 14),
                child: Divider(height: 1),
              ),
          ],
          if (editable &&
              !state.lines.any((line) => line.productId == 'vimo_robot')) ...[
            const SizedBox(height: 16),
            OutlinedButton.icon(
              key: const ValueKey('shop-add-robot'),
              onPressed: () => cubit.addItem('vimo_robot', shopRobotColor),
              icon: const Icon(Icons.add_rounded),
              label: const Text('أضف فيمو إلى طلبك'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _line(BuildContext context, ShopCartLine line) {
    final p = context.vimo;
    final cubit = context.read<ShopCubit>();
    final product = state.products.firstWhere(
      (product) => product.id == line.productId,
    );
    final previewed = state.preview[line.productId]?.argb == line.color.argb;
    return Column(
      key: ValueKey('shop-line-${line.id}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            IconBadge(shopProductIcon(line.productId), size: 40),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    product.title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                      height: 1.6,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 7,
                    runSpacing: 4,
                    children: [
                      ShopColorDot(Color(line.color.argb), size: 15),
                      Text(
                        line.color.name,
                        style: TextStyle(color: p.muted, fontSize: 12),
                      ),
                      if (line.color.name == 'لون مخصص')
                        Text(
                          '#${line.color.hex}',
                          textDirection: TextDirection.ltr,
                          style: TextStyle(color: p.muted, fontSize: 11),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            if (editable)
              IconButton(
                key: ValueKey('shop-remove-${line.id}'),
                tooltip: 'حذف ${product.title} ${line.color.name}',
                onPressed: state.busy ? null : () => cubit.removeItem(line.id),
                icon: Icon(Icons.close_rounded, color: p.muted, size: 19),
              ),
          ],
        ),
        const SizedBox(height: 11),
        if (editable)
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 5,
            children: [
              ShopQuantityControl(
                prefix: 'shop-quantity-${line.id}',
                value: line.quantity,
                enabled: !state.busy,
                onChanged: (value) => cubit.updateQuantity(line.id, value),
              ),
              if (!product.isBase)
                TextButton.icon(
                  key: ValueKey('shop-wear-${line.id}'),
                  onPressed: () => previewed
                      ? cubit.removePreview(line.productId)
                      : cubit.previewColor(line.productId, line.color),
                  icon: Icon(
                    previewed
                        ? Icons.visibility_rounded
                        : Icons.visibility_outlined,
                    size: 19,
                  ),
                  label: Text(
                    previewed ? 'في المعاينة' : 'معاينة',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
            ],
          )
        else
          Text(
            'الكمية: ${line.quantity}',
            style: TextStyle(color: p.muted, fontSize: 12),
          ),
      ],
    );
  }
}
