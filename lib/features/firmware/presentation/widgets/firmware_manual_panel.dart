import 'package:flutter/material.dart';
import 'package:vimo/core/theme/app_theme.dart';
import 'package:vimo/core/presentation/widgets.dart';
import 'package:vimo/features/firmware/presentation/manager/firmware_state.dart';

class FirmwareManualPanel extends StatelessWidget {
  const FirmwareManualPanel({
    super.key,
    required this.state,
    required this.onPick,
    required this.onInstall,
    required this.onReload,
  });
  final FirmwareState state;
  final VoidCallback onPick, onInstall, onReload;
  @override
  Widget build(BuildContext context) {
    final selected = state.selected, reason = state.blockedReason;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          OutlinedButton.icon(
            onPressed: state.locked ? null : onPick,
            icon: const Icon(Icons.file_open_outlined),
            label: Text(
              state.picking
                  ? 'جارٍ فحص الملف…'
                  : 'أو اختيار ملف .vimo من الهاتف',
            ),
          ),
          if (selected != null) ...[
            const SizedBox(height: 12),
            Text(selected.fileName, textDirection: TextDirection.ltr),
            Text(
              'الإصدار الجديد: ${selected.version} • ${(selected.imageSize / 1024).toStringAsFixed(0)} KB',
            ),
            const Text(
              'تم فحص سلامة الملف. الروبوت يتحقق من توقيع الناشر قبل الكتابة.',
            ),
          ],
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: reason == null ? onInstall : null,
            icon: const Icon(Icons.system_update_alt),
            label: const Text('تحديث الروبوت الآن'),
          ),
          if (selected != null && reason != null) ...[
            const SizedBox(height: 10),
            Text(
              'سبب تعطيل التحديث: $reason',
              style: TextStyle(color: context.vimo.error, height: 1.6),
            ),
            if (!state.working && !state.picking && !state.loading)
              TextButton.icon(
                onPressed: state.checkingOnline || state.downloading
                    ? null
                    : onReload,
                icon: const Icon(Icons.refresh),
                label: const Text('فحص اتصال وحالة OTA من جديد'),
              ),
          ],
        ],
      ),
    );
  }
}
