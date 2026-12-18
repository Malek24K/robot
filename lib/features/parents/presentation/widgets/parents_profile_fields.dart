import 'package:flutter/material.dart';
import 'package:vimo/core/presentation/components/pro_components.dart';
import 'package:vimo/core/theme/app_theme.dart';
import '../../domain/entities/parents_models.dart';
import '../../domain/usecases/parents_usecases.dart';
import 'parents_form_pair.dart';

class ParentsProfileFields extends StatelessWidget {
  const ParentsProfileFields({
    super.key,
    required this.name,
    required this.age,
    required this.language,
    required this.onLanguage,
    required this.enabled,
  });
  final TextEditingController name, age;
  final String language;
  final ValueChanged<String> onLanguage;
  final bool enabled;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextFormField(
        key: const ValueKey('parents-name'),
        controller: name,
        enabled: enabled,
        textInputAction: TextInputAction.next,
        maxLines: 1,
        autocorrect: false,
        enableSuggestions: false,
        enableIMEPersonalizedLearning: false,
        decoration: const InputDecoration(
          labelText: 'اسم الطفل',
          helperText: 'اسم قصير في سطر واحد، ليظهر على شاشة فيمو.',
          helperMaxLines: 2,
          prefixIcon: Icon(Icons.person_outline),
        ),
        validator: (value) {
          try {
            ParentsUseCases.validateProfile(
              ChildProfile(name: value ?? '', age: 1),
            );
            return null;
          } on ParentsFailure catch (error) {
            return error.message;
          }
        },
      ),
      const SizedBox(height: 20),
      ParentsFormPair(
        first: NumberField(
          key: const ValueKey('parents-age'),
          controller: age,
          label: 'العمر بالسنوات',
          min: 1,
          max: 14,
          enabled: enabled,
        ),
        second: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'لغة شاشة الطفل',
              style: TextStyle(
                color: context.vimo.ink,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 9,
              runSpacing: 9,
              children: [
                ChoiceChip(
                  key: const ValueKey('parents-language-ar'),
                  label: const Text('العربية'),
                  selected: language == 'ar',
                  onSelected: enabled ? (_) => onLanguage('ar') : null,
                ),
                ChoiceChip(
                  key: const ValueKey('parents-language-en'),
                  label: const Text('English'),
                  selected: language == 'en',
                  onSelected: enabled ? (_) => onLanguage('en') : null,
                ),
              ],
            ),
          ],
        ),
      ),
    ],
  );
}
