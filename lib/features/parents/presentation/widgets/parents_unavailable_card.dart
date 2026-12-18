import 'package:flutter/material.dart';
import 'package:vimo/core/presentation/components/pro_components.dart';
import 'package:vimo/core/theme/app_theme.dart';

class ParentsUnavailableCard extends StatelessWidget {
  const ParentsUnavailableCard({
    super.key,
    required this.title,
    required this.description,
    required this.icon,
    required this.onRetry,
    this.onConnect,
    this.connectLabel = 'الاتصال والتحديثات',
  });
  final String title, description, connectLabel;
  final IconData icon;
  final Future<void> Function() onRetry;
  final VoidCallback? onConnect;

  @override
  Widget build(BuildContext context) => ProSurface(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: IconBadge(icon, size: 56),
        ),
        const SizedBox(height: 14),
        SectionLabel(title),
        Text(
          description,
          style: TextStyle(color: context.vimo.muted, height: 1.8),
        ),
        const SizedBox(height: 22),
        if (onConnect != null) ...[
          ProButton(
            key: const ValueKey('parents-open-connection'),
            label: connectLabel,
            icon: Icons.settings_input_antenna_outlined,
            onPressed: () async {
              onConnect!();
              return null;
            },
          ),
          const SizedBox(height: 10),
        ],
        ProButton(
          key: const ValueKey('parents-retry'),
          label: 'إعادة الفحص',
          icon: Icons.refresh_outlined,
          secondary: onConnect != null,
          onPressed: () async {
            await onRetry();
            return null;
          },
        ),
      ],
    ),
  );
}
