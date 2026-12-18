import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:vimo/core/presentation/components/pro_components.dart';
import 'package:vimo/core/theme/app_theme.dart';
import 'package:vimo/features/robot/presentation/manager/robot_cubit.dart';

class RobotMessageDialog extends StatefulWidget {
  const RobotMessageDialog({super.key, required this.cubit});
  final RobotCubit cubit;
  @override
  State<RobotMessageDialog> createState() => _RobotMessageDialogState();
}

class _RobotMessageDialogState extends State<RobotMessageDialog> {
  final _input = TextEditingController();
  final _form = GlobalKey<FormState>();
  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => BlocBuilder<RobotCubit, RobotState>(
    bloc: widget.cubit,
    buildWhen: (before, after) => before.operation != after.operation,
    builder: (context, state) => PopScope(
      canPop: !state.working,
      child: AlertDialog(
        scrollable: true,
        titlePadding: const EdgeInsets.fromLTRB(22, 24, 22, 12),
        contentPadding: const EdgeInsets.fromLTRB(22, 0, 22, 12),
        actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
        title: const Row(
          children: [
            IconBadge(Icons.chat_bubble_outline_rounded, size: 40),
            SizedBox(width: 12),
            Expanded(
              child: Text(
                'رسالة لشاشة فيمو',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 420,
          child: Form(
            key: _form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'أرسل عبارة قصيرة ليعرضها الروبوت.',
                  style: TextStyle(
                    color: context.vimo.muted,
                    fontSize: 12,
                    height: 1.8,
                  ),
                ),
                const SizedBox(height: 20),
                TextFormField(
                  controller: _input,
                  enabled: !state.working,
                  maxLength: 100,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'رسالتك',
                    hintText: 'خطوة صغيرة، وإنجاز جديد',
                    alignLabelWithHint: true,
                  ),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'اكتب رسالتك أولًا.'
                      : null,
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: state.working ? null : () => Navigator.pop(context),
            child: const Text('إلغاء'),
          ),
          SizedBox(
            width: 180,
            child: ProButton(
              label: 'إرسال الرسالة',
              icon: Icons.send_outlined,
              busy: state.working,
              onPressed: state.working
                  ? null
                  : () async {
                      if (!_form.currentState!.validate()) return false;
                      final ok = await widget.cubit.sendMessage(_input.text);
                      if (ok == true && context.mounted) Navigator.pop(context);
                      return ok;
                    },
            ),
          ),
        ],
      ),
    ),
  );
}
