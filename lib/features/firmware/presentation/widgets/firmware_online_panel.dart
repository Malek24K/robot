import 'package:flutter/material.dart';
import 'package:vimo/core/presentation/widgets.dart';
import 'package:vimo/features/firmware/presentation/manager/firmware_state.dart';

class FirmwareOnlinePanel extends StatelessWidget {
  const FirmwareOnlinePanel({
    super.key,
    required this.state,
    required this.onCheck,
    required this.onDownload,
    required this.onCancel,
  });
  final FirmwareState state;
  final VoidCallback onCheck, onDownload, onCancel;
  @override
  Widget build(BuildContext context) {
    final release = state.release;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'البحث عن تحديث جديد',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Text(
            !state.feedConfigured
                ? 'رابط نشر الإصدارات غير مضبوط في هذا التطبيق. يمكن تحديث فيمو يدوياً بالأسفل.'
                : 'يتحقق التطبيق من موقع ناشر فيمو عبر HTTPS؛ لن يثبّت أي تحديث دون موافقتك.',
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: state.locked || state.status == null ? null : onCheck,
            icon: const Icon(Icons.cloud_download_outlined),
            label: Text(
              state.checkingOnline
                  ? 'جارٍ التحقق من الإصدارات…'
                  : 'التحقق من وجود تحديث',
            ),
          ),
          if (release != null && state.status != null) ...[
            const SizedBox(height: 12),
            Text(
              release.newer
                  ? 'تحديث متوفر: ${release.version}'
                  : 'أحدث إصدار منشور (${release.version}) ليس أحدث من نسخة روبوتك.',
            ),
            if (release.notes.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(release.notes),
              ),
            if (release.newer) ...[
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: state.locked ? null : onDownload,
                icon: const Icon(Icons.download_outlined),
                label: const Text('تنزيل التحديث والتحقق منه'),
              ),
            ],
          ],
          if (state.downloading && release != null) ...[
            const SizedBox(height: 12),
            LinearProgressIndicator(
              value: (state.downloadedBytes / release.fileSize)
                  .clamp(0.0, 1.0)
                  .toDouble(),
            ),
            Text(
              'تم تنزيل ${(state.downloadedBytes * 100 / release.fileSize).floor()}% — دون تثبيت بعد',
            ),
            TextButton(
              onPressed: state.downloadCancelled ? null : onCancel,
              child: const Text('إلغاء التنزيل'),
            ),
          ],
        ],
      ),
    );
  }
}
