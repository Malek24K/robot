import 'package:flutter/material.dart';
import 'package:vimo/features/firmware/domain/entities/firmware_models.dart';
import 'package:vimo/core/presentation/widgets.dart';
import 'package:vimo/features/firmware/presentation/manager/firmware_state.dart';

class FirmwareProgressPanel extends StatelessWidget {
  const FirmwareProgressPanel({
    super.key,
    required this.state,
    required this.onCancel,
  });
  final FirmwareState state;
  final VoidCallback onCancel;
  @override
  Widget build(BuildContext context) => Panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(state.stageText),
        const SizedBox(height: 16),
        LinearProgressIndicator(
          value: state.progress?.stage == FirmwareStage.sending
              ? state.progress!.fraction
              : null,
        ),
        if (state.progress != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              '${(state.progress!.fraction * 100).floor()}% من الملف — النجاح بعد التحقق من إعادة التشغيل',
            ),
          ),
        if (state.canCancel)
          TextButton(
            onPressed: state.cancelRequested ? null : onCancel,
            child: Text(
              state.cancelRequested
                  ? 'جارٍ إلغاء الرفع…'
                  : 'إلغاء قبل إعادة التشغيل',
            ),
          ),
      ],
    ),
  );
}
