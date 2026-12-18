import 'package:flutter/material.dart';

import 'package:vimo/core/theme/app_theme.dart';
import 'package:vimo/features/shop/presentation/shop_route.dart';

/// Visible on Home and above the robot hero, even without a paired device.
class ShopEntryCard extends StatelessWidget {
  const ShopEntryCard({super.key, this.onTap});
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.vimo;
    return Semantics(
      button: true,
      label: 'افتح متجر فيمو واختر الروبوت وإضافاته',
      child: Material(
        color: p.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: p.primaryBright.withValues(alpha: .28)),
        ),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.centerRight,
              end: Alignment.centerLeft,
              colors: [p.primarySoft, p.surface],
            ),
          ),
          child: InkWell(
            onTap: onTap ?? () => showVimoShop(context),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topRight,
                        end: Alignment.bottomLeft,
                        colors: [
                          Color.lerp(p.primary, Colors.white, .16)!,
                          p.primary,
                        ],
                      ),
                      borderRadius: BorderRadius.circular(15),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: .2),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: p.primary.withValues(alpha: .2),
                          blurRadius: 16,
                          offset: const Offset(0, 5),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.shopping_bag_outlined,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'متجر فيمو',
                          style: TextStyle(
                            color: p.ink,
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'فيمو وإضافاته، بالألوان اللي تحبّها',
                          style: TextStyle(
                            color: p.muted,
                            fontSize: 12,
                            height: 1.6,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: p.surface.withValues(alpha: .65),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: p.line),
                    ),
                    child: Icon(
                      Icons.arrow_back_rounded,
                      color: p.primaryBright,
                      size: 17,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
