import 'package:flutter/material.dart';

import 'package:vimo/core/theme/app_theme.dart';
import 'package:vimo/core/presentation/widgets.dart';

class CloudAccountPanel extends StatelessWidget {
  const CloudAccountPanel({
    super.key,
    required this.email,
    required this.friendCode,
    required this.busy,
    required this.onSignOut,
  });
  final String email, friendCode;
  final bool busy;
  final VoidCallback onSignOut;
  @override
  Widget build(BuildContext context) => Panel(
    color: VimoColors.mint,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('أهلاً فيك', style: AppTypography.section),
        const SizedBox(height: 8),
        SelectableText(email, textDirection: TextDirection.ltr),
        const SizedBox(height: 10),
        Text('رمز صداقتك: ${friendCode.isEmpty ? 'جارٍ التحميل' : friendCode}'),
        TextButton(
          onPressed: busy ? null : onSignOut,
          child: const Text('تسجيل الخروج'),
        ),
      ],
    ),
  );
}
