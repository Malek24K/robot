import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:vimo/core/presentation/components/pro_components.dart';
import 'package:vimo/features/shop/domain/entities/shop_models.dart';
import 'package:vimo/features/shop/presentation/widgets/shop_ui_components.dart';

class ShopCustomerForm extends StatefulWidget {
  const ShopCustomerForm({
    super.key,
    required this.customer,
    required this.onChanged,
    required this.errors,
    this.enabled = true,
  });
  final ShopCustomer customer;
  final ValueChanged<ShopCustomer> onChanged;
  final Map<String, String> errors;
  final bool enabled;
  @override
  State<ShopCustomerForm> createState() => ShopCustomerFormState();
}

class ShopCustomerFormState extends State<ShopCustomerForm> {
  late final _controllers = <String, TextEditingController>{
    'name': TextEditingController(text: widget.customer.name),
    'phone': TextEditingController(text: widget.customer.phone),
    'city': TextEditingController(text: widget.customer.city),
    'address': TextEditingController(text: widget.customer.address),
    'note': TextEditingController(text: widget.customer.note),
  };
  final _nodes = <String, FocusNode>{
    for (final field in ['name', 'phone', 'city', 'address', 'note'])
      field: FocusNode(),
  };

  void _changed(String _) => widget.onChanged(
    ShopCustomer(
      name: _controllers['name']!.text,
      phone: _controllers['phone']!.text,
      city: _controllers['city']!.text,
      address: _controllers['address']!.text,
      note: _controllers['note']!.text,
    ),
  );

  void focusFirstError(Map<String, String> errors) {
    for (final entry in _nodes.entries) {
      if (!errors.containsKey(entry.key)) continue;
      entry.value.requestFocus();
      final fieldContext = entry.value.context;
      if (fieldContext != null) {
        Scrollable.ensureVisible(
          fieldContext,
          alignment: .2,
          duration: MediaQuery.disableAnimationsOf(fieldContext)
              ? Duration.zero
              : const Duration(milliseconds: 220),
        );
      }
      return;
    }
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    for (final node in _nodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ProSurface(
    child: AutofillGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ShopSectionTitle(
            'بياناتك لإتمام الطلب',
            subtitle:
                'ستظهر هذه البيانات في رسالة واتساب لتأكيد طلبك والتواصل معك.',
          ),
          _field(
            'name',
            'الاسم الكامل',
            Icons.person_outline_rounded,
            max: 80,
            autofill: const [AutofillHints.name],
            next: 'phone',
          ),
          const SizedBox(height: 18),
          _field(
            'phone',
            'رقم التواصل',
            Icons.phone_outlined,
            max: 30,
            keyboard: TextInputType.phone,
            autofill: const [AutofillHints.telephoneNumber],
            next: 'city',
            phone: true,
          ),
          const SizedBox(height: 18),
          _field(
            'city',
            'المدينة',
            Icons.location_city_outlined,
            max: 80,
            autofill: const [AutofillHints.addressCity],
            next: 'address',
          ),
          const SizedBox(height: 18),
          _field(
            'address',
            'عنوان التوصيل · اختياري',
            Icons.location_on_outlined,
            max: 250,
            autofill: const [AutofillHints.fullStreetAddress],
            next: 'note',
          ),
          const SizedBox(height: 18),
          _field(
            'note',
            'ملاحظات الطلب · اختياري',
            Icons.edit_note_rounded,
            max: 500,
            keyboard: TextInputType.multiline,
            lines: 3,
          ),
        ],
      ),
    ),
  );

  Widget _field(
    String id,
    String label,
    IconData icon, {
    required int max,
    String? next,
    List<String>? autofill,
    TextInputType keyboard = TextInputType.text,
    int lines = 1,
    bool phone = false,
  }) => TextField(
    key: ValueKey('shop-$id'),
    controller: _controllers[id],
    focusNode: _nodes[id],
    enabled: widget.enabled,
    keyboardType: keyboard,
    textInputAction: next != null
        ? TextInputAction.next
        : TextInputAction.newline,
    minLines: lines,
    maxLines: lines == 1 ? 1 : 6,
    textDirection: phone ? TextDirection.ltr : null,
    textAlign: TextAlign.start,
    autofillHints: autofill,
    autocorrect: !phone,
    enableSuggestions: !phone,
    inputFormatters: [
      if (phone)
        TextInputFormatter.withFunction(
          (_, value) =>
              value.copyWith(text: DigitsOnlyFormatter.normalize(value.text)),
        ),
      LengthLimitingTextInputFormatter(max),
    ],
    onChanged: _changed,
    onSubmitted: next != null ? (_) => _nodes[next]!.requestFocus() : null,
    decoration: InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon),
      errorText: widget.errors[id],
      errorMaxLines: 3,
      alignLabelWithHint: lines > 1,
      helperText: phone ? 'اكتب رقمك مع رمز البلد.' : null,
      helperMaxLines: 2,
    ),
  );
}
