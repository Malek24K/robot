import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:vimo/core/domain/entities/robot_models.dart';
import 'package:vimo/core/theme/app_theme.dart';
import 'package:vimo/features/session/presentation/manager/app_bloc.dart';
import 'package:vimo/core/presentation/widgets.dart';
import 'package:vimo/core/presentation/components/pro_components.dart';
import 'package:vimo/features/routines/presentation/manager/routine_editor_cubit.dart';
import 'package:vimo/features/routines/presentation/widgets/routine_icon.dart';
import 'package:vimo/features/routines/presentation/widgets/routine_time_fields.dart';
import 'package:vimo/features/routines/presentation/widgets/routine_kind_selector.dart';
import 'package:vimo/features/routines/presentation/widgets/routine_repeat_days.dart';

class RoutineEditor extends StatelessWidget {
  const RoutineEditor({super.key, required this.app, this.initial});
  final AppBloc app;
  final Routine? initial;
  @override
  Widget build(BuildContext context) => BlocProvider(
    create: (_) => RoutineEditorCubit(
      initial: initial,
      save: (routine) => act(context, app, () => app.saveRoutine(routine)),
      remove: (id) => act(context, app, () => app.removeRoutine(id)),
    ),
    child: BlocListener<RoutineEditorCubit, RoutineEditorState>(
      listenWhen: (previous, current) => previous.status != current.status,
      listener: (context, state) {
        if (state.status == RoutineEditorStatus.saved ||
            state.status == RoutineEditorStatus.deleted)
          Navigator.pop(context);
      },
      child: _RoutineEditorForm(app: app),
    ),
  );
}

class _RoutineEditorForm extends StatefulWidget {
  const _RoutineEditorForm({required this.app});
  final AppBloc app;
  @override
  State<_RoutineEditorForm> createState() => _RoutineEditorFormState();
}

class _RoutineEditorFormState extends State<_RoutineEditorForm> {
  final _form = GlobalKey<FormState>();
  late final _editor = context.read<RoutineEditorCubit>();
  late final _title = TextEditingController(text: _editor.state.title);
  late final _hour = TextEditingController(text: _editor.state.hour);
  late final _minute = TextEditingController(text: _editor.state.minute);
  @override
  void dispose() {
    _title.dispose();
    _hour.dispose();
    _minute.dispose();
    super.dispose();
  }

  Future<bool?> _save() async {
    if (widget.app.busy) return null;
    _editor.validate();
    if (!_form.currentState!.validate()) return null;
    FocusManager.instance.primaryFocus?.unfocus();
    return _editor.submit();
  }

  Future<bool?> _delete() async {
    if (widget.app.busy || _editor.state.busy) return null;
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        icon: Icon(Icons.delete_outline, color: context.vimo.error),
        title: const Text('حذف هذا الروتين؟'),
        content: Text(
          'سيُحذف «${_editor.state.title}» من الهاتف. أرسل الروتين بعد ذلك لتحديث فيمو.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('حذف الروتين'),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return null;
    return _editor.delete();
  }

  @override
  Widget build(BuildContext context) => BlocSelector<AppBloc, AppState, bool>(
    bloc: widget.app,
    selector: (state) => state.session.busy,
    builder: (context, appBusy) =>
        BlocBuilder<RoutineEditorCubit, RoutineEditorState>(
          builder: (context, state) {
            final p = context.vimo;
            final disabled = appBusy || state.busy;
            return PopScope(
              canPop: !state.busy,
              child: AnimatedPadding(
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                padding: EdgeInsets.only(
                  bottom: MediaQuery.viewInsetsOf(context).bottom,
                ),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(22, 0, 22, 28),
                  child: Form(
                    key: _form,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Reveal(
                          child: Row(
                            children: [
                              AnimatedSwitcher(
                                duration:
                                    MediaQuery.disableAnimationsOf(context)
                                    ? Duration.zero
                                    : const Duration(milliseconds: 260),
                                switchInCurve: Curves.easeOutCubic,
                                switchOutCurve: Curves.easeIn,
                                transitionBuilder: (child, animation) =>
                                    FadeTransition(
                                      opacity: animation,
                                      child: ScaleTransition(
                                        scale: animation,
                                        child: child,
                                      ),
                                    ),
                                child: IconBadge(
                                  routineIcon(state.action),
                                  key: ValueKey(state.action),
                                  size: 48,
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      state.editingExisting
                                          ? 'تعديل الروتين'
                                          : 'روتين جديد',
                                      style: TextStyle(
                                        color: p.ink,
                                        fontSize: 23,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      'تفاصيل بسيطة ليوم منظّم',
                                      style: TextStyle(
                                        color: p.muted,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: 'إغلاق',
                                onPressed: disabled
                                    ? null
                                    : () => Navigator.pop(context),
                                icon: const Icon(Icons.close_outlined),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 26),
                        TextFormField(
                          key: const ValueKey('routine-title'),
                          controller: _title,
                          enabled: !disabled,
                          maxLength: 40,
                          textInputAction: TextInputAction.next,
                          onChanged: _editor.changeTitle,
                          decoration: const InputDecoration(
                            labelText: 'اسم الروتين',
                            hintText: 'مثلًا: وقت شرب الماء',
                            counterText: '',
                            prefixIcon: Icon(Icons.edit_note_outlined),
                          ),
                          validator: (value) =>
                              value == null || value.trim().isEmpty
                              ? 'اكتب اسمًا للروتين'
                              : value.trim().runes.length > 40
                              ? 'استخدم 40 حرفًا كحد أقصى'
                              : null,
                        ),
                        const SizedBox(height: 24),
                        RoutineTimeFields(
                          hour: _hour,
                          minute: _minute,
                          period: state.period,
                          enabled: !disabled,
                          onHour: _editor.changeHour,
                          onMinute: _editor.changeMinute,
                          onPeriod: _editor.changePeriod,
                        ),
                        const SizedBox(height: 24),
                        RoutineKindSelector(
                          action: state.action,
                          enabled: !disabled,
                          onChanged: _editor.changeAction,
                        ),
                        const SizedBox(height: 24),
                        RoutineRepeatDays(
                          days: state.days,
                          enabled: !disabled,
                          showError: state.showValidation && state.days == 0,
                          onToggle: _editor.toggleDay,
                          onToggleAll: _editor.toggleAllDays,
                        ),
                        const SizedBox(height: 28),
                        if (state.status == RoutineEditorStatus.failed)
                          const Notice(
                            'لم يتم تأكيد حفظ التغييرات. يمكنك المحاولة مرة أخرى.',
                            warning: true,
                          ),
                        ProButton(
                          label: 'حفظ الروتين',
                          icon: Icons.check_outlined,
                          busy: state.busy,
                          onPressed: disabled ? null : _save,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'يُحفظ على الهاتف أولًا. أرسله إلى فيمو من صفحة روتيني.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: p.muted,
                            fontSize: 12,
                            height: 1.6,
                          ),
                        ),
                        if (state.editingExisting) ...[
                          const SizedBox(height: 16),
                          ProButton(
                            label: 'حذف الروتين',
                            icon: Icons.delete_outline,
                            secondary: true,
                            destructive: true,
                            onPressed: disabled ? null : _delete,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
  );
}
