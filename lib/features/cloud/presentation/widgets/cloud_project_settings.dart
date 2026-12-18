import 'package:flutter/material.dart';

import 'package:vimo/core/presentation/components/pro_components.dart';
import 'package:vimo/core/presentation/widgets.dart';

class CloudProjectSettings extends StatefulWidget {
  const CloudProjectSettings({
    super.key,
    required this.initialUrl,
    required this.initialKey,
    required this.configured,
    required this.busy,
    required this.onSave,
  });
  final String initialUrl, initialKey;
  final bool configured, busy;
  final Future<bool?> Function(String url, String key) onSave;
  @override
  State<CloudProjectSettings> createState() => _CloudProjectSettingsState();
}

class _CloudProjectSettingsState extends State<CloudProjectSettings> {
  final _formKey = GlobalKey<FormState>();
  late final _url = TextEditingController(text: widget.initialUrl);
  late final _key = TextEditingController(text: widget.initialKey);
  bool _showKey = false, _dirty = false;
  @override
  void didUpdateWidget(covariant CloudProjectSettings oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_dirty && oldWidget.initialUrl != widget.initialUrl)
      _url.text = widget.initialUrl;
    if (!_dirty && oldWidget.initialKey != widget.initialKey)
      _key.text = widget.initialKey;
  }

  @override
  void dispose() {
    _url.dispose();
    _key.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Panel(
    child: ExpansionTile(
      key: const PageStorageKey('cloud-project-settings'),
      tilePadding: EdgeInsets.zero,
      initiallyExpanded: !widget.configured,
      title: const Text(
        '1. إعداد مشروع Supabase',
        style: TextStyle(fontWeight: FontWeight.w700),
      ),
      subtitle: const Text('نفس المشروع على هواتف جميع الأصدقاء'),
      children: [
        Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 14),
              TextFormField(
                controller: _url,
                enabled: !widget.busy,
                textDirection: TextDirection.ltr,
                autocorrect: false,
                keyboardType: TextInputType.url,
                onChanged: (_) => _dirty = true,
                decoration: const InputDecoration(
                  labelText: 'Project URL',
                  hintText: 'https://PROJECT.supabase.co',
                ),
                validator: (value) =>
                    (value ?? '').trim().isEmpty ? 'أدخل عنوان المشروع' : null,
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _key,
                enabled: !widget.busy,
                textDirection: TextDirection.ltr,
                obscureText: !_showKey,
                autocorrect: false,
                enableSuggestions: false,
                onChanged: (_) => _dirty = true,
                decoration: InputDecoration(
                  labelText: 'Publishable / anon key',
                  suffixIcon: IconButton(
                    tooltip: _showKey
                        ? 'إخفاء المفتاح العام'
                        : 'إظهار المفتاح العام',
                    onPressed: () => setState(() => _showKey = !_showKey),
                    icon: Icon(
                      _showKey
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                    ),
                  ),
                ),
                validator: (value) => (value ?? '').trim().isEmpty
                    ? 'أدخل المفتاح العام للمشروع'
                    : null,
              ),
              const SizedBox(height: 14),
              const Notice(
                'شغّل ملف backend/supabase.sql في SQL Editor لمشروع جديد. لا تلصق service_role أو أي مفتاح سري إداري هنا.',
                warning: true,
              ),
              ProButton(
                label: 'حفظ إعدادات السحابة',
                icon: Icons.cloud_done_outlined,
                secondary: true,
                busy: widget.busy,
                onPressed: () async {
                  if (!_formKey.currentState!.validate()) return null;
                  final success = await widget.onSave(_url.text, _key.text);
                  if (success == true && mounted) _dirty = false;
                  return success;
                },
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ],
    ),
  );
}
