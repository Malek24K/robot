import 'package:vimo/features/appearance/domain/entities/theme_preference.dart';

abstract interface class PreferencesRepository {
  Future<ThemePreference> readTheme();
  Future<void> saveTheme(ThemePreference preference);
}
