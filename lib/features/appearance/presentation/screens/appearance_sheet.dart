import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:vimo/features/appearance/presentation/widgets/appearance_option.dart';
export 'package:vimo/features/appearance/presentation/widgets/appearance_option.dart';
import 'package:vimo/core/presentation/components/pro_components.dart';
import 'package:vimo/features/appearance/presentation/manager/appearance_cubit.dart';

class AppearanceSheet extends StatelessWidget {
  const AppearanceSheet({super.key, required this.cubit});
  final AppearanceCubit cubit;

  @override
  Widget build(BuildContext context) =>
      BlocConsumer<AppearanceCubit, AppearanceState>(
        bloc: cubit,
        listenWhen: (before, after) =>
            before.saveError != after.saveError && after.saveError.isNotEmpty,
        listener: (context, state) => ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(state.saveError))),
        builder: (context, state) => SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 26),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SectionLabel(
                  'مظهر يناسبك',
                  subtitle: state.isSaving
                      ? 'جارٍ حفظ اختيارك…'
                      : 'يمكنك تغيير المظهر في أي وقت.',
                ),
                for (final option in const [
                  (
                    ThemePreference.light,
                    'فاتح',
                    'خلفية هادئة وتفاصيل واضحة',
                    Icons.light_mode_outlined,
                  ),
                  (
                    ThemePreference.dark,
                    'داكن',
                    'درجات داكنة ولمسات بنفسجية',
                    Icons.dark_mode_outlined,
                  ),
                  (
                    ThemePreference.system,
                    'حسب الجهاز',
                    'يتبع مظهر هاتفك تلقائيًا',
                    Icons.brightness_auto_outlined,
                  ),
                ])
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: AppearanceOption(
                      title: option.$2,
                      subtitle: option.$3,
                      icon: option.$4,
                      selected: state.preference == option.$1,
                      onTap: () => cubit.select(option.$1),
                    ),
                  ),
                const SizedBox(height: 10),
                ProButton(
                  label: 'تم',
                  icon: Icons.check_rounded,
                  onPressed: () async {
                    Navigator.pop(context);
                    return null;
                  },
                ),
              ],
            ),
          ),
        ),
      );
}
