import 'package:flutter/material.dart';

import 'package:vimo/core/theme/app_theme.dart';
import 'package:vimo/core/presentation/components/pro_components.dart';
import 'package:vimo/core/presentation/widgets.dart';
import 'package:vimo/features/cloud/presentation/models/cloud_view_data.dart';

class CloudAuthForm extends StatefulWidget {
  const CloudAuthForm({
    super.key,
    required this.busy,
    required this.configured,
    required this.preconfigured,
    required this.onSubmit,
    required this.onSendCode,
  });
  final bool busy, configured, preconfigured;
  final Future<CloudAuthResult> Function(CloudAuthSubmission submission)
  onSubmit;
  final Future<bool?> Function(CloudAuthMode mode, String email) onSendCode;
  @override
  State<CloudAuthForm> createState() => _CloudAuthFormState();
}

class _CloudAuthFormState extends State<CloudAuthForm> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController(),
      _email = TextEditingController(),
      _password = TextEditingController(),
      _otp = TextEditingController();
  CloudAuthMode _mode = CloudAuthMode.login;
  bool _submitting = false;
  bool get _locked => widget.busy || _submitting;
  @override
  void dispose() {
    for (final c in [_name, _email, _password, _otp]) {
      c.dispose();
    }
    super.dispose();
  }

  String get _submitLabel => switch (_mode) {
    CloudAuthMode.signup => 'إنشاء حساب',
    CloudAuthMode.verify => 'تأكيد الحساب',
    CloudAuthMode.recovery => 'تغيير كلمة المرور',
    CloudAuthMode.login => 'تسجيل الدخول',
  };

  Future<bool?> _submit() async {
    if (!_formKey.currentState!.validate() || _locked) return null;
    setState(() => _submitting = true);
    try {
      final result = await widget.onSubmit(
        CloudAuthSubmission(
          mode: _mode,
          name: _name.text,
          email: _email.text,
          password: _password.text,
          otp: _otp.text,
        ),
      );
      if (!mounted) return result.success;
      if (result.success) {
        _password.clear();
        _otp.clear();
      }
      return result.success;
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) => Panel(
    child: Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('حسابك', style: AppTypography.section),
          const SizedBox(height: 12),
          Wrap(
            spacing: 7,
            runSpacing: 6,
            children: [
              for (final option in const {
                CloudAuthMode.login: 'دخول',
                CloudAuthMode.signup: 'حساب جديد',
                CloudAuthMode.verify: 'تأكيد البريد',
                CloudAuthMode.recovery: 'استعادة',
              }.entries)
                ChoiceChip(
                  label: Text(option.value),
                  selected: _mode == option.key,
                  onSelected: _locked
                      ? null
                      : (_) => setState(() {
                          _mode = option.key;
                        }),
                ),
            ],
          ),
          const SizedBox(height: 16),
          if (_mode == CloudAuthMode.signup) ...[
            TextFormField(
              controller: _name,
              enabled: !_locked,
              maxLength: 32,
              decoration: const InputDecoration(labelText: 'اسمك للأصدقاء'),
              validator: (value) =>
                  (value ?? '').trim().isEmpty ? 'أدخل اسمك' : null,
            ),
            const SizedBox(height: 12),
          ],
          TextFormField(
            controller: _email,
            enabled: !_locked,
            textDirection: TextDirection.ltr,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            decoration: const InputDecoration(labelText: 'البريد الإلكتروني'),
            validator: (value) =>
                (value ?? '').trim().isEmpty ? 'أدخل البريد الإلكتروني' : null,
          ),
          const SizedBox(height: 14),
          if (_mode == CloudAuthMode.verify ||
              _mode == CloudAuthMode.recovery) ...[
            TextFormField(
              controller: _otp,
              enabled: !_locked,
              textDirection: TextDirection.ltr,
              keyboardType: TextInputType.number,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'رمز البريد الإلكتروني',
              ),
              validator: (value) =>
                  (value ?? '').trim().isEmpty ? 'أدخل رمز التحقق' : null,
            ),
            const SizedBox(height: 12),
            TextButton(
              onPressed: _locked || !widget.configured
                  ? null
                  : () async {
                      if (_email.text.trim().isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('أدخل البريد الإلكتروني أولًا.'),
                          ),
                        );
                        return;
                      }
                      await widget.onSendCode(_mode, _email.text);
                    },
              child: const Text('إرسال رمز إلى البريد'),
            ),
          ],
          if (_mode != CloudAuthMode.verify) ...[
            TextFormField(
              controller: _password,
              enabled: !_locked,
              obscureText: true,
              textDirection: TextDirection.ltr,
              enableSuggestions: false,
              autocorrect: false,
              decoration: InputDecoration(
                labelText: _mode == CloudAuthMode.recovery
                    ? 'كلمة المرور الجديدة'
                    : 'كلمة المرور',
              ),
              validator: (value) => (value ?? '').isEmpty
                  ? 'أدخل كلمة المرور'
                  : _mode == CloudAuthMode.recovery && value!.length < 8
                  ? 'استخدم 8 خانات على الأقل'
                  : null,
            ),
            const SizedBox(height: 18),
          ],
          ProButton(
            label: _submitLabel,
            icon: Icons.login_rounded,
            busy: _locked,
            onPressed: widget.configured ? _submit : null,
          ),
          if (!widget.preconfigured) ...[
            const SizedBox(height: 12),
            Text(
              'لتأكيد الحساب عبر الرمز أو استعادة كلمة المرور، استخدم {{ .Token }} في قالب البريد داخل Supabase. رابط التفعيل العادي يعمل أيضًا، ثم تعود لتسجيل الدخول.',
              style: AppTypography.caption.copyWith(
                color: context.vimo.muted,
                height: 1.8,
              ),
            ),
          ],
        ],
      ),
    ),
  );
}
