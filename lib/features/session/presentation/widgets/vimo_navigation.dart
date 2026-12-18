import 'package:flutter/material.dart';
import 'package:molten_navigationbar_flutter/molten_navigationbar_flutter.dart';
import 'package:vimo/core/theme/app_theme.dart';

class _Destination {
  const _Destination(this.label, this.icon);
  final String label;
  final IconData icon;
}

/// Physical tab positions in Molten are mapped explicitly for Arabic RTL.
class VimoNavigation extends StatelessWidget {
  const VimoNavigation({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
  });
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  static const items = [
    _Destination('الرئيسية', Icons.home_outlined),
    _Destination('التركيز', Icons.timelapse_outlined),
    _Destination('روتيني', Icons.calendar_month_outlined),
    _Destination('روبوتي', Icons.smart_toy_outlined),
  ];
  @override
  Widget build(BuildContext context) {
    final p = context.vimo;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final order = rtl ? [3, 2, 1, 0] : [0, 1, 2, 3];
    final reduced = MediaQuery.disableAnimationsOf(context);
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(16, 4, 16, 10),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: p.primary.withValues(alpha: p.isDark ? .14 : .08),
                    blurRadius: 26,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  MoltenBottomNavigationBar(
                    key: const Key('vimo-molten-navigation'),
                    selectedIndex: order.indexOf(selectedIndex),
                    onTabChange: (physical) => onSelected(order[physical]),
                    barHeight: 58,
                    domeHeight: 18,
                    domeCircleSize: 50,
                    domeWidth: 86,
                    barColor: Color.lerp(p.surface, p.surfaceAlt, .35),
                    domeCircleColor: p.primary,
                    borderColor: p.primaryBright.withValues(alpha: .25),
                    borderSize: 1,
                    borderRaduis: const BorderRadius.vertical(
                      top: Radius.circular(22),
                    ),
                    duration: reduced
                        ? Duration.zero
                        : const Duration(milliseconds: 380),
                    curve: Curves.easeOutCubic,
                    tabs: [
                      for (final index in order)
                        MoltenTab(
                          selectedColor: AppColors.white,
                          unselectedColor: p.muted,
                          icon: Semantics(
                            label: items[index].label,
                            selected: index == selectedIndex,
                            button: true,
                            child: Center(
                              child: Icon(items[index].icon, size: 23),
                            ),
                          ),
                        ),
                    ],
                  ),
                  Container(
                    decoration: BoxDecoration(
                      color: Color.lerp(p.surface, p.surfaceAlt, .35),
                      borderRadius: const BorderRadius.vertical(
                        bottom: Radius.circular(22),
                      ),
                      border: Border(
                        left: BorderSide(
                          color: p.primaryBright.withValues(alpha: .25),
                        ),
                        right: BorderSide(
                          color: p.primaryBright.withValues(alpha: .25),
                        ),
                        bottom: BorderSide(
                          color: p.primaryBright.withValues(alpha: .25),
                        ),
                      ),
                    ),
                    padding: const EdgeInsets.only(bottom: 7),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final index in order)
                          Expanded(
                            child: Semantics(
                              selected: index == selectedIndex,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(10),
                                onTap: () => onSelected(index),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 3,
                                    vertical: 3,
                                  ),
                                  child: Text(
                                    items[index].label,
                                    textDirection: TextDirection.rtl,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      height: 1.5,
                                      fontWeight: selectedIndex == index
                                          ? FontWeight.w800
                                          : FontWeight.w500,
                                      color: selectedIndex == index
                                          ? p.primaryBright
                                          : p.muted,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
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
