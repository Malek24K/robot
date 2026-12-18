import 'package:flutter/material.dart';

import 'package:vimo/features/pairing/domain/entities/setup_models.dart';
import 'package:vimo/core/theme/app_theme.dart';

/// Presentation only. Network scanning and secure provisioning remain in services.
class SetupNetworkList extends StatelessWidget {
  const SetupNetworkList({
    super.key,
    required this.networks,
    required this.selectedSsid,
    required this.busy,
    required this.onSelected,
    required this.onRefresh,
  });

  final List<SetupNetwork> networks;
  final String selectedSsid;
  final bool busy;
  final ValueChanged<SetupNetwork> onSelected;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final p = context.vimo;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (networks.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Row(
              children: [
                Icon(
                  busy ? Icons.wifi_find_outlined : Icons.router_outlined,
                  color: p.muted,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    busy
                        ? 'نبحث عن شبكات البيت القريبة…'
                        : 'لم تظهر شبكتك؟ قرّب فيمو من الراوتر، أو اكتب اسم الشبكة أدناه.',
                    style: TextStyle(color: p.muted, height: 1.7),
                  ),
                ),
              ],
            ),
          ),
        if (networks.isNotEmpty)
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 264),
            child: ListView.separated(
              primary: false,
              shrinkWrap: true,
              padding: const EdgeInsets.only(top: 4, bottom: 4),
              itemCount: networks.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final network = networks[index];
                final selected = selectedSsid == network.ssid;
                return Semantics(
                  selected: selected,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    decoration: BoxDecoration(
                      color: selected ? p.primarySoft : p.surfaceAlt,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: selected ? p.primaryBright : p.line,
                        width: selected ? 1.5 : 1,
                      ),
                    ),
                    child: Material(
                      type: MaterialType.transparency,
                      borderRadius: BorderRadius.circular(18),
                      clipBehavior: Clip.antiAlias,
                      child: ListTile(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 3,
                        ),
                        leading: Icon(
                          network.open ? Icons.wifi_outlined : Icons.wifi_lock,
                          color: selected ? p.primaryBright : p.muted,
                        ),
                        title: Text(
                          network.ssid,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textDirection: TextDirection.ltr,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          '${network.open ? 'شبكة مفتوحة' : 'محمية بكلمة سر'} · '
                          '${network.rssi >= -60
                              ? 'إشارة قوية'
                              : network.rssi >= -75
                              ? 'إشارة متوسطة'
                              : 'إشارة ضعيفة'}',
                          style: TextStyle(color: p.muted, fontSize: 12),
                        ),
                        trailing: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 180),
                          child: Icon(
                            selected
                                ? Icons.check_circle_outlined
                                : Icons.radio_button_unchecked,
                            key: ValueKey(selected),
                            color: selected ? p.primaryBright : p.line,
                            size: 22,
                          ),
                        ),
                        onTap: busy ? null : () => onSelected(network),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: TextButton.icon(
            onPressed: busy ? null : onRefresh,
            icon: const Icon(Icons.refresh_outlined, size: 18),
            label: const Text('تحديث الشبكات'),
          ),
        ),
      ],
    );
  }
}
