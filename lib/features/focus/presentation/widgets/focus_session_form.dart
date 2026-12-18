import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:vimo/core/theme/app_theme.dart';
import 'package:vimo/core/presentation/components/pro_components.dart';
import 'package:vimo/features/focus/presentation/manager/focus_draft_cubit.dart';

class FocusSessionForm extends StatefulWidget {
  const FocusSessionForm({
    super.key,
    required this.busy,
    required this.connected,
    required this.completed,
    required this.onSubmit,
    required this.onConnect,
  });
  final bool busy, connected, completed;
  final Future<bool?> Function(FocusDraftState) onSubmit;
  final VoidCallback onConnect;
  @override
  State<FocusSessionForm> createState() => _FocusSessionFormState();
}

class _FocusSessionFormState extends State<FocusSessionForm> {
  final _form = GlobalKey<FormState>();
  late final FocusDraftCubit _draft = context.read<FocusDraftCubit>();
  late final _title = TextEditingController(text: _draft.state.title);
  late final _minutes = TextEditingController(text: _draft.state.minutes);
  late final _break = TextEditingController(text: _draft.state.breakMinutes);
  @override
  void dispose() {
    _title.dispose();
    _minutes.dispose();
    _break.dispose();
    super.dispose();
  }

  Future<bool?> _submit() async {
    if (!_form.currentState!.validate() || !_draft.state.valid) return null;
    FocusManager.instance.primaryFocus?.unfocus();
    return widget.onSubmit(_draft.state);
  }

  @override
  Widget build(BuildContext context) => ProSurface(
    radius: 28,
    padding: const EdgeInsets.all(20),
    child: Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionLabel(
            widget.completed ? 'جلسة جديدة' : 'جهّز جلستك',
            subtitle: 'مهمة واحدة، ووقت مخصص لها.',
            action: const IconBadge(Icons.tune_rounded, size: 40),
          ),
          TextFormField(
            key: const ValueKey('focus-title'),
            controller: _title,
            enabled: !widget.busy,
            maxLength: 40,
            textInputAction: TextInputAction.next,
            onChanged: _draft.changeTitle,
            decoration: const InputDecoration(
              labelText: 'ما الذي تريد إنجازه؟',
              hintText: 'مثلًا: مراجعة الفصل الأول',
              counterText: '',
              prefixIcon: Icon(Icons.edit_note_rounded),
            ),
            validator: (value) => (value ?? '').trim().runes.length > 40
                ? 'استخدم 40 حرفًا كحد أقصى'
                : null,
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Icon(
                Icons.keyboard_alt_outlined,
                size: 16,
                color: context.vimo.primaryBright,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  'المدة بالدقائق',
                  style: TextStyle(
                    color: context.vimo.muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 15),
          LayoutBuilder(
            builder: (context, bounds) {
              final fields = <Widget>[
                NumberField(
                  key: const ValueKey('focus-minutes'),
                  controller: _minutes,
                  label: 'مدة التركيز',
                  suffix: 'دقيقة',
                  min: 1,
                  max: 120,
                  enabled: !widget.busy,
                  onChanged: _draft.changeMinutes,
                ),
                NumberField(
                  key: const ValueKey('focus-break'),
                  controller: _break,
                  label: 'مدة الاستراحة',
                  suffix: 'دقيقة',
                  min: 0,
                  max: 60,
                  enabled: !widget.busy,
                  onChanged: _draft.changeBreak,
                ),
              ];
              if (bounds.maxWidth < 290 ||
                  MediaQuery.textScalerOf(context).scale(1) > 1.3) {
                return Column(
                  children: [fields[0], const SizedBox(height: 14), fields[1]],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: fields[0]),
                  const SizedBox(width: 12),
                  Expanded(child: fields[1]),
                ],
              );
            },
          ),
          const SizedBox(height: 10),
          Text(
            'تركيز من 1 إلى 120 دقيقة • استراحة من 0 إلى 60 دقيقة',
            style: TextStyle(
              fontSize: 11,
              height: 1.7,
              color: context.vimo.muted,
            ),
          ),
          const SizedBox(height: 24),
          ProButton(
            label: widget.connected ? 'ابدأ التركيز' : 'اربط فيمو للبدء',
            icon: widget.connected
                ? Icons.play_arrow_rounded
                : Icons.link_rounded,
            busy: widget.busy,
            onPressed: widget.busy
                ? null
                : widget.connected
                ? _submit
                : () async {
                    widget.onConnect();
                    return null;
                  },
          ),
        ],
      ),
    ),
  );
}
