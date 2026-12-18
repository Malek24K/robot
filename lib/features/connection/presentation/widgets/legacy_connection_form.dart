import 'package:flutter/material.dart';
import 'package:vimo/core/presentation/components/pro_components.dart';

/// Every mounted legacy form owns its Form key and field controllers. No static
/// keys, cached widget trees, or controller transfer between routes/theme builds.
class LegacyConnectionForm extends StatefulWidget {
  const LegacyConnectionForm({
    super.key,
    required this.initialHost,
    required this.busy,
    required this.onConnect,
  });
  final String initialHost;
  final bool busy;
  final Future<bool?> Function(String, String) onConnect;
  @override
  State<LegacyConnectionForm> createState() => _LegacyConnectionFormState();
}

class _LegacyConnectionFormState extends State<LegacyConnectionForm> {
  final _form = GlobalKey<FormState>();
  late final _host = TextEditingController(text: widget.initialHost);
  final _deviceKey = TextEditingController();
  bool _obscure = true;
  @override
  void dispose() {
    _host.dispose();
    _deviceKey.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Form(
    key: _form,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextFormField(
          key: const ValueKey('legacy-host'),
          controller: _host,
          enabled: !widget.busy,
          textDirection: TextDirection.ltr,
          keyboardType: TextInputType.url,
          autocorrect: false,
          textInputAction: TextInputAction.next,
          validator: (value) => value == null || value.trim().isEmpty
              ? 'أدخل عنوان الروبوت.'
              : null,
          decoration: const InputDecoration(
            labelText: 'عنوان الروبوت',
            prefixIcon: Icon(Icons.dns_outlined),
          ),
        ),
        const SizedBox(height: 16),
        TextFormField(
          key: const ValueKey('legacy-key'),
          controller: _deviceKey,
          enabled: !widget.busy,
          textDirection: TextDirection.ltr,
          obscureText: _obscure,
          autocorrect: false,
          enableSuggestions: false,
          validator: (value) =>
              !RegExp(r'^[a-fA-F0-9]{32,64}$').hasMatch((value ?? '').trim())
              ? 'أدخل مفتاحًا سداسيًا من 32 إلى 64 خانة.'
              : null,
          decoration: InputDecoration(
            labelText: 'مفتاح الجهاز',
            prefixIcon: const Icon(Icons.key_outlined),
            suffixIcon: IconButton(
              key: const ValueKey('legacy-key-visibility'),
              tooltip: _obscure ? 'إظهار المفتاح' : 'إخفاء المفتاح',
              onPressed: widget.busy
                  ? null
                  : () => setState(() => _obscure = !_obscure),
              icon: Icon(
                _obscure
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
              ),
            ),
          ),
        ),
        const SizedBox(height: 18),
        ProButton(
          label: 'اتصال يدوي',
          icon: Icons.link_outlined,
          secondary: true,
          busy: widget.busy,
          onPressed: widget.busy
              ? null
              : () async {
                  if (!_form.currentState!.validate()) return false;
                  FocusScope.of(context).unfocus();
                  return widget.onConnect(_host.text, _deviceKey.text);
                },
        ),
      ],
    ),
  );
}
