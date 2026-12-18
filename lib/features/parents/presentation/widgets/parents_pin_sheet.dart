import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:vimo/core/presentation/components/pro_components.dart';
import 'package:vimo/core/presentation/widgets.dart';
import 'package:vimo/core/theme/app_theme.dart';
import '../manager/parents_cubit.dart';
import 'parents_pin_field.dart';

class ParentsPinSheet extends StatefulWidget {
  const ParentsPinSheet({super.key, required this.cubit});
  final ParentsCubit cubit;

  @override
  State<ParentsPinSheet> createState() => _ParentsPinSheetState();
}

class _ParentsPinSheetState extends State<ParentsPinSheet>
    with WidgetsBindingObserver {
  final _form = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirmation = TextEditingController();
  int _fieldsRevision = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  void _clear() {
    _current.clear();
    _next.clear();
    _confirmation.clear();
    if (mounted) setState(() => _fieldsRevision++);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _clear();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _current.dispose();
    _next.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  Future<bool?> _submit() async {
    if (!_form.currentState!.validate()) return false;
    final current = _current.text,
        next = _next.text,
        confirmation = _confirmation.text;
    _clear();
    FocusScope.of(context).unfocus();
    final result = await widget.cubit.changePin(current, next, confirmation);
    if (result == true && mounted) Navigator.of(context).pop(true);
    return result;
  }

  @override
  Widget build(
    BuildContext context,
  ) => BlocConsumer<ParentsCubit, ParentsState>(
    bloc: widget.cubit,
    listenWhen: (before, after) => before.phase != after.phase,
    listener: (context, state) {
      if (state.phase != ParentsPhase.ready) {
        _clear();
        if (mounted) Navigator.of(context).pop();
      }
    },
    builder: (context, state) {
      final enabled =
          !state.busy &&
          state.cooldownSeconds == 0 &&
          state.phase == ParentsPhase.ready;
      return Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(22, 16, 22, 26),
            child: Form(
              key: _form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Center(
                    child: Container(
                      width: 38,
                      height: 4,
                      decoration: BoxDecoration(
                        color: context.vimo.line,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  const SectionLabel(
                    'تغيير رمز الأهل',
                    subtitle:
                        'أدخل الرمز الحالي، ثم اختر رمزًا جديدًا من ستة أرقام.',
                  ),
                  if (state.error.isNotEmpty)
                    Notice(
                      state.error,
                      key: const ValueKey('parents-pin-error'),
                      warning: true,
                    ),
                  if (state.cooldownSeconds > 0)
                    Notice(
                      'يمكنك المحاولة بعد ' +
                          state.cooldownSeconds.toString() +
                          ' ثانية.',
                      icon: Icons.hourglass_empty_outlined,
                    ),
                  ParentsPinField(
                    key: ValueKey('current-$_fieldsRevision'),
                    fieldKey: 'parents-current-pin',
                    controller: _current,
                    label: 'رمز الأهل الحالي',
                    enabled: enabled,
                  ),
                  const SizedBox(height: 18),
                  ParentsPinField(
                    key: ValueKey('next-$_fieldsRevision'),
                    fieldKey: 'parents-new-pin',
                    controller: _next,
                    label: 'الرمز الجديد',
                    enabled: enabled,
                  ),
                  const SizedBox(height: 18),
                  ParentsPinField(
                    key: ValueKey('confirmation-$_fieldsRevision'),
                    fieldKey: 'parents-confirm-pin',
                    controller: _confirmation,
                    matches: _next,
                    label: 'تأكيد الرمز الجديد',
                    enabled: enabled,
                  ),
                  const SizedBox(height: 24),
                  ProButton(
                    key: const ValueKey('parents-submit-pin'),
                    label: 'حفظ الرمز الجديد',
                    icon: Icons.verified_user_outlined,
                    busy: state.busy,
                    onPressed: enabled ? _submit : null,
                  ),
                  TextButton(
                    onPressed: state.busy
                        ? null
                        : () => Navigator.of(context).pop(),
                    child: const Text('رجوع'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}
