import 'package:vimo/features/appearance/domain/entities/theme_preference.dart';

/// Storage representation kept separate from the domain preference.
abstract final class ThemePreferenceModel {
  static ThemePreference decode(String? value) => switch (value) {
    'light' => ThemePreference.light,
    'dark' => ThemePreference.dark,
    _ => ThemePreference.system,
  };

  static String encode(ThemePreference value) => value.name;
}
