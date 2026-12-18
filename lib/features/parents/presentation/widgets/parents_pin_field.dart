import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:vimo/core/presentation/components/pro_components.dart';
import 'package:vimo/core/theme/app_theme.dart';
import '../../domain/entities/parents_models.dart';
import '../../domain/usecases/parents_usecases.dart';

class ParentsPinField extends StatefulWidget {
  const ParentsPinField({
    super.key,
    required this.controller,
    required this.label,
    required this.fieldKey,
    this.enabled = true,
    this.secret = true,
    this.matches,
  });
  final TextEditingController controller;
  final TextEditingController? matches;
  final String label, fieldKey;
  final bool enabled, secret;

  @override
  State<ParentsPinField> createState() => _ParentsPinFieldState();
}

class _ParentsPinFieldState extends State<ParentsPinField> {
  bool _revealed = false;

  @override
  Widget build(BuildContext context) => TextFormField(
    key: ValueKey(widget.fieldKey),
    controller: widget.controller,
    enabled: widget.enabled,
    obscureText: widget.secret && !_revealed,
    keyboardType: TextInputType.number,
    textInputAction: TextInputAction.next,
    textDirection: TextDirection.ltr,
    textAlign: TextAlign.center,
    autocorrect: false,
    enableSuggestions: false,
    enableIMEPersonalizedLearning: false,
    inputFormatters: [
      const DigitsOnlyFormatter(),
      LengthLimitingTextInputFormatter(6),
    ],
    style: TextStyle(
      fontSize: 23,
      fontWeight: FontWeight.w700,
      letterSpacing: 5,
      color: context.vimo.ink,
    ),
    decoration: InputDecoration(
      labelText: widget.label,
      helperText: 'ستة أرقام، ويمكن أن تبدأ بصفر.',
      helperMaxLines: 2,
      floatingLabelBehavior: FloatingLabelBehavior.always,
      prefixIcon: Icon(widget.secret ? Icons.lock_outline : Icons.pin_outlined),
      suffixIcon: widget.secret
          ? IconButton(
              tooltip: _revealed ? 'إخفاء الرمز' : 'إظهار الرمز',
              onPressed: widget.enabled
                  ? () => setState(() => _revealed = !_revealed)
                  : null,
              icon: Icon(
                _revealed
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
              ),
            )
          : null,
    ),
    validator: (value) {
      try {
        final pin = ParentsUseCases.pin(value ?? '');
        if (widget.matches != null &&
            pin !=
                ParentsUseCases.normalizeDigits(widget.matches!.text.trim())) {
          return 'تأكيد الرمز غير مطابق.';
        }
        return null;
      } on ParentsFailure catch (error) {
        return error.message;
      }
    },
  );
}
