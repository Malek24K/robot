import 'package:flutter/material.dart';
import 'package:vimo/core/theme/app_theme.dart';
import 'package:vimo/core/domain/entities/robot_models.dart';
import 'package:vimo/core/presentation/components/pro_components.dart';

class FocusSessionActions extends StatelessWidget {
  const FocusSessionActions({
    super.key,
    required this.focus,
    required this.busy,
    required this.connected,
    required this.onToggle,
    required this.onCancel,
    required this.onConnect,
  });
  final FocusState focus;
  final bool busy, connected;
  final Future<bool?> Function() onToggle, onCancel;
  final VoidCallback onConnect;
  @override
  Widget build(BuildContext context) => ProSurface(
    radius: 28,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionLabel(
          'إدارة الجلسة',
          subtitle: 'تحكّم بإيقاعك وأكمل عندما تكون جاهزًا.',
          action: IconBadge(Icons.tune_rounded, size: 40),
        ),
        Divider(height: 1, color: context.vimo.line),
        const SizedBox(height: 20),
        ProButton(
          label: focus.status == 'paused' ? 'متابعة الجلسة' : 'إيقاف مؤقت',
          icon: focus.status == 'paused'
              ? Icons.play_arrow_rounded
              : Icons.pause_rounded,
          busy: busy,
          onPressed: !connected || busy || focus.status == 'waiting_clock'
              ? null
              : onToggle,
        ),
        const SizedBox(height: 12),
        ProButton(
          label: 'إنهاء الجلسة',
          icon: Icons.stop_rounded,
          secondary: true,
          onPressed: !connected || busy ? null : onCancel,
        ),
        if (!connected) ...[
          const SizedBox(height: 12),
          TextButton.icon(
            onPressed: onConnect,
            icon: const Icon(Icons.wifi_outlined),
            label: const Text('إعادة الاتصال بفيمو'),
          ),
        ],
      ],
    ),
  );
}
