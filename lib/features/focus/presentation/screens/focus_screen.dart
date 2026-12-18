import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:vimo/core/theme/app_theme.dart';
import 'package:vimo/features/session/presentation/manager/app_bloc.dart';
import 'package:vimo/core/presentation/widgets.dart';
import 'package:vimo/core/presentation/components/pro_components.dart';
import 'package:vimo/features/focus/presentation/manager/focus_draft_cubit.dart';
import 'package:vimo/features/focus/presentation/manager/focus_view_data.dart';
import 'package:vimo/features/focus/presentation/widgets/focus_session_actions.dart';
import 'package:vimo/features/focus/presentation/widgets/focus_session_form.dart';
import 'package:vimo/features/focus/presentation/widgets/focus_timer_card.dart';

class FocusScreen extends StatelessWidget {
  const FocusScreen({super.key, required this.app, required this.onConnect});
  final AppBloc app;
  final VoidCallback onConnect;
  @override
  Widget build(BuildContext context) => BlocProvider(
    create: (_) => FocusDraftCubit(),
    child: _FocusView(app: app, onConnect: onConnect),
  );
}

class _FocusView extends StatelessWidget {
  const _FocusView({required this.app, required this.onConnect});
  final AppBloc app;
  final VoidCallback onConnect;
  Future<bool?> _cancel(BuildContext context) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        icon: Icon(Icons.stop_circle_outlined, color: context.vimo.error),
        title: const Text('إنهاء الجلسة؟'),
        content: const Text('لن تُحتسب الجلسة غير المكتملة ضمن إنجازاتك.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('متابعة التركيز'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('إنهاء الجلسة'),
          ),
        ],
      ),
    );
    if (yes != true || !context.mounted) return null;
    return act(context, app, () => app.controlFocus('cancel'));
  }

  @override
  Widget build(
    BuildContext context,
  ) => BlocSelector<AppBloc, AppState, FocusViewData>(
    bloc: app,
    selector: (state) => FocusViewData.fromSession(state.session),
    builder: (context, data) => BlocBuilder<FocusDraftCubit, FocusDraftState>(
      builder: (context, draft) {
        final timer = FocusTimerCard(
          focus: data.focus,
          remainingSeconds: data.remaining,
          draft: draft,
        );
        final controls = data.focus.active
            ? FocusSessionActions(
                focus: data.focus,
                busy: data.busy,
                connected: data.connected,
                onConnect: onConnect,
                onToggle: () => act(
                  context,
                  app,
                  () => app.controlFocus(
                    data.focus.status == 'paused' ? 'resume' : 'pause',
                  ),
                ),
                onCancel: () => _cancel(context),
              )
            : FocusSessionForm(
                busy: data.busy,
                connected: data.connected,
                completed: data.focus.status == 'completed',
                onConnect: onConnect,
                onSubmit: (draft) => act(
                  context,
                  app,
                  () => app.startFocus(
                    draft.title,
                    draft.focusValue!,
                    draft.breakValue!,
                  ),
                  'بدأت الجلسة على الروبوت.',
                ),
              );
        return PageBody(
          children: [
            const Reveal(
              child: SectionHeading(
                'جلسة التركيز',
                subtitle: 'وقت أقل للتشتّت، ومساحة أكبر للإنجاز.',
              ),
            ),
            if (!data.connected)
              Notice(
                data.focus.active
                    ? 'العدّ المعروض تقديري من آخر اتصال. لن تُحتسب الجلسة مكتملة قبل تأكيد الروبوت.'
                    : 'اربط فيمو لبدء جلسة التركيز ومتابعتها من هنا.',
                warning: true,
                icon: Icons.wifi_off_outlined,
              ),
            Reveal(
              delay: 60,
              child: LayoutBuilder(
                builder: (context, bounds) {
                  if (bounds.maxWidth >= 680 &&
                      MediaQuery.textScalerOf(context).scale(1) <= 1.3) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: timer),
                        const SizedBox(width: 22),
                        Expanded(child: controls),
                      ],
                    );
                  }
                  return Column(
                    children: [timer, const SizedBox(height: 20), controls],
                  );
                },
              ),
            ),
            const SizedBox(height: 20),
          ],
        );
      },
    ),
  );
}
