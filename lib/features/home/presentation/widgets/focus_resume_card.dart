import 'package:flutter/material.dart';

import 'package:vimo/core/utils.dart';
import 'package:vimo/core/presentation/components/pro_components.dart';
import 'package:vimo/core/presentation/widgets.dart';
import 'package:vimo/features/home/presentation/models/home_view_data.dart';

class FocusResumeCard extends StatelessWidget {
  const FocusResumeCard({super.key, required this.data, required this.onTap});
  final HomeFocusData data;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => data.active
      ? Padding(
          padding: const EdgeInsets.only(bottom: 22),
          child: Reveal(
            child: ClayAction(
              title: data.paused ? 'جلستك متوقفة مؤقتًا' : 'جلسة قيد المتابعة',
              subtitle: data.connected
                  ? '${data.title} · ${clockText(data.remainingSeconds)}'
                  : 'أعد الاتصال للتحقق من وقت الجلسة على فيمو.',
              icon: Icons.timelapse_outlined,
              onTap: onTap,
            ),
          ),
        )
      : const SizedBox.shrink();
}
