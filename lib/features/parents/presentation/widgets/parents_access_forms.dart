import 'package:flutter/material.dart';
import 'package:vimo/core/presentation/components/pro_components.dart';
import 'package:vimo/core/presentation/widgets.dart';
import 'package:vimo/core/theme/app_theme.dart';
import '../../domain/entities/parents_models.dart';
import 'parents_form_pair.dart';
import 'parents_pin_field.dart';
import 'parents_profile_fields.dart';

class ParentsLoginForm extends StatefulWidget {
  const ParentsLoginForm({
    super.key,
    required this.busy,
    required this.blocked,
    required this.onSubmit,
  });
  final bool busy, blocked;
  final Future<bool?> Function(String pin) onSubmit;

  @override
  ParentsLoginFormState createState() => ParentsLoginFormState();
}

class ParentsLoginFormState extends State<ParentsLoginForm> {
  final _form = GlobalKey<FormState>();
  final _pin = TextEditingController();
  int _fieldRevision = 0;

  void clearSensitive() {
    _pin.clear();
    if (mounted) setState(() => _fieldRevision++);
  }

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  Future<bool?> _submit() async {
    if (!_form.currentState!.validate()) return false;
    final pin = _pin.text;
    clearSensitive();
    FocusScope.of(context).unfocus();
    return widget.onSubmit(pin);
  }

  @override
  Widget build(BuildContext context) => ProSurface(
    child: Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Align(
            alignment: AlignmentDirectional.centerStart,
            child: IconBadge(Icons.lock_person_outlined, size: 52),
          ),
          const SizedBox(height: 12),
          const SectionLabel(
            'إعدادات طفلك، بإذن منك.',
            subtitle: 'أدخل رمز الأهل لعرض الملف وإدارة الوقت والراحة.',
          ),
          ParentsPinField(
            key: ValueKey(_fieldRevision),
            fieldKey: 'parents-pin',
            controller: _pin,
            label: 'رمز الأهل',
            enabled: !widget.busy && !widget.blocked,
          ),
          const SizedBox(height: 22),
          ProButton(
            key: const ValueKey('parents-login'),
            label: 'فتح لوحة الأهل',
            icon: Icons.lock_open_outlined,
            busy: widget.busy,
            onPressed: widget.blocked ? null : _submit,
          ),
          const SizedBox(height: 14),
          Text(
            'ستحتاج إلى الرمز مجددًا بعد إغلاق اللوحة أو انتقال التطبيق إلى الخلفية.',
            style: TextStyle(
              color: context.vimo.muted,
              fontSize: 12,
              height: 1.7,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'استخدم الرمز الذي أنشأته عند الإعداد. لا يوجد رمز افتراضي.',
            style: TextStyle(
              color: context.vimo.muted,
              fontSize: 12,
              height: 1.7,
            ),
          ),
        ],
      ),
    ),
  );
}

class ParentsEnrollmentForm extends StatefulWidget {
  const ParentsEnrollmentForm({
    super.key,
    required this.parentWindow,
    required this.busy,
    required this.blocked,
    required this.onCheck,
    required this.onSubmit,
  });
  final bool parentWindow, busy, blocked;
  final Future<void> Function() onCheck;
  final Future<bool?> Function({
    required ChildProfile profile,
    required String code,
    required String newPin,
    required String confirmation,
  })
  onSubmit;

  @override
  ParentsEnrollmentFormState createState() => ParentsEnrollmentFormState();
}

class ParentsEnrollmentFormState extends State<ParentsEnrollmentForm> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _age = TextEditingController();
  final _code = TextEditingController();
  final _pin = TextEditingController();
  final _confirmation = TextEditingController();
  String _language = 'ar';
  int _secretRevision = 0;

  void clearSensitive() {
    _name.clear();
    _age.clear();
    _clearCodes();
  }

  void _clearCodes() {
    _code.clear();
    _pin.clear();
    _confirmation.clear();
    if (mounted) setState(() => _secretRevision++);
  }

  @override
  void dispose() {
    for (final controller in [_name, _age, _code, _pin, _confirmation]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<bool?> _submit() async {
    if (!_form.currentState!.validate()) return false;
    final profile = ChildProfile(
      name: _name.text,
      age: int.parse(_age.text),
      language: _language,
    );
    final code = _code.text, pin = _pin.text, confirmation = _confirmation.text;
    _clearCodes();
    FocusScope.of(context).unfocus();
    return widget.onSubmit(
      profile: profile,
      code: code,
      newPin: pin,
      confirmation: confirmation,
    );
  }

  @override
  Widget build(BuildContext context) {
    final enabled = !widget.busy && !widget.blocked;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ProSurface(
          accent: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SectionLabel(
                'لنجهّز مساحة الطفل.',
                subtitle: 'ابدأ من فيمو، ثم أكمل الإعداد هنا.',
              ),
              const _SetupStep(
                number: 1,
                title: 'على شبكة البيت نفسها',
                text: 'تأكد أن الهاتف وفيمو متصلان بشبكة البيت.',
                icon: Icons.wifi_outlined,
              ),
              const _SetupStep(
                number: 2,
                title: 'افتح إعداد الأطفال',
                text:
                    'المس الرأس واضغط الزر معًا 3 ثوانٍ، ثم اتركهما قبل مرور 6 ثوانٍ.',
                icon: Icons.touch_app_outlined,
              ),
              const _SetupStep(
                number: 3,
                title: 'راجع الرمز على الشاشة',
                text: 'سيظهر رمز من ستة أرقام. صالح لمدة 3 دقائق من ظهوره.',
                icon: Icons.pin_outlined,
              ),
              const SizedBox(height: 12),
              if (widget.parentWindow)
                const Notice(
                  'نافذة الإعداد مفتوحة. أدخل رمز الشاشة وأنشئ رمز الأهل الخاص بك.',
                  icon: Icons.check_circle_outline,
                )
              else
                ProButton(
                  key: const ValueKey('parents-check-window'),
                  label: 'ظهر الرمز، افحص جاهزية فيمو',
                  icon: Icons.sync_outlined,
                  busy: widget.busy,
                  onPressed: enabled
                      ? () async {
                          await widget.onCheck();
                          return null;
                        }
                      : null,
                ),
            ],
          ),
        ),
        if (widget.parentWindow) ...[
          const SizedBox(height: 18),
          ProSurface(
            child: Form(
              key: _form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SectionLabel(
                    'ملف الطفل',
                    subtitle: 'تُحفظ هذه الإعدادات على فيمو.',
                  ),
                  ParentsProfileFields(
                    name: _name,
                    age: _age,
                    language: _language,
                    enabled: enabled,
                    onLanguage: (value) => setState(() => _language = value),
                  ),
                  const SizedBox(height: 24),
                  ParentsPinField(
                    key: ValueKey('code-$_secretRevision'),
                    fieldKey: 'parents-setup-code',
                    controller: _code,
                    label: 'الرمز الظاهر على فيمو',
                    secret: false,
                    enabled: enabled,
                  ),
                  const SizedBox(height: 24),
                  const SectionLabel(
                    'رمز الأهل',
                    subtitle:
                        'اختر ستة أرقام واحتفظ بها لفتح الإعدادات والخروج من وضع الأطفال.',
                  ),
                  ParentsFormPair(
                    first: ParentsPinField(
                      key: ValueKey('pin-$_secretRevision'),
                      fieldKey: 'parents-new-pin',
                      controller: _pin,
                      label: 'رمز الأهل الجديد',
                      enabled: enabled,
                    ),
                    second: ParentsPinField(
                      key: ValueKey('confirm-$_secretRevision'),
                      fieldKey: 'parents-confirm-pin',
                      controller: _confirmation,
                      matches: _pin,
                      label: 'تأكيد رمز الأهل',
                      enabled: enabled,
                    ),
                  ),
                  const SizedBox(height: 24),
                  ProButton(
                    key: const ValueKey('parents-enroll'),
                    label: 'حفظ الملف وبدء وضع الأطفال',
                    icon: Icons.check_circle_outline,
                    busy: widget.busy,
                    onPressed: enabled ? _submit : null,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'بعد الحفظ ستظهر حدود الوقت والراحة التي أكدها فيمو لتراجعها.',
                    style: TextStyle(
                      color: context.vimo.muted,
                      height: 1.7,
                      fontSize: 12,
                    ),
                  ),
                  TextButton.icon(
                    onPressed: enabled ? widget.onCheck : null,
                    icon: const Icon(Icons.refresh_outlined),
                    label: const Text('اختفى رمز الشاشة؟ أعد فحص الحالة'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _SetupStep extends StatelessWidget {
  const _SetupStep({
    required this.number,
    required this.title,
    required this.text,
    required this.icon,
  });
  final int number;
  final String title, text;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        IconBadge(icon, size: 40),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$number. $title',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                text,
                style: TextStyle(
                  color: context.vimo.muted,
                  fontSize: 12,
                  height: 1.7,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
