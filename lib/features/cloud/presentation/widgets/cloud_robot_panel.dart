import 'package:flutter/material.dart';

import 'package:vimo/core/theme/app_theme.dart';
import 'package:vimo/core/presentation/components/pro_components.dart';
import 'package:vimo/core/presentation/widgets.dart';
import 'package:vimo/features/cloud/presentation/models/cloud_view_data.dart';

class CloudRobotPanel extends StatelessWidget {
  const CloudRobotPanel({
    super.key,
    required this.data,
    required this.onBind,
    required this.onUnbind,
  });
  final CloudViewData data;
  final Future<bool?> Function() onBind;
  final VoidCallback onUnbind;
  @override
  Widget build(BuildContext context) => Panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('وصول الرسائل للروبوت', style: AppTypography.section),
        const SizedBox(height: 12),
        Text(
          !data.hasRemoteRobot
              ? 'لا يوجد روبوت مربوط بهذا الحساب بعد.'
              : data.recentlySeen
              ? 'الروبوت اتصل بالسحابة خلال آخر 90 ثانية.'
              : 'الروبوت مسجّل؛ لم يصل اتصال حديث منه.',
          style: AppTypography.body,
        ),
        if (data.lastSeen != null)
          Text(
            'آخر اتصال سحابي: ${data.lastSeen!.toLocal()}',
            style: AppTypography.caption.copyWith(color: context.vimo.muted),
          ),
        if (data.robotCloudReady)
          Text(
            'آخر رمز HTTP من الجهاز: ${data.cloudHttpStatus == 0 ? 'لم يُجرَ اتصال بعد' : data.cloudHttpStatus}',
            style: AppTypography.caption,
          ),
        const SizedBox(height: 18),
        ProButton(
          label: data.hasRemoteRobot
              ? 'تجديد ربط الروبوت'
              : 'ربط هذا الروبوت بحسابي',
          icon: Icons.cloud_sync_outlined,
          busy: data.busy,
          onPressed: data.connected ? onBind : null,
        ),
        if (!data.connected)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              'اربط الهاتف بالروبوت على الشبكة المحلية أولًا.',
              style: AppTypography.caption.copyWith(color: context.vimo.muted),
            ),
          ),
        if (data.hasRemoteRobot)
          TextButton(
            onPressed: data.busy ? null : onUnbind,
            child: const Text('فصل الروبوت عن السحابة'),
          ),
      ],
    ),
  );
}
