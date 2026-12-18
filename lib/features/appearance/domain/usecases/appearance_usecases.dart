import 'package:vimo/features/appearance/domain/entities/theme_preference.dart';
import 'package:vimo/features/appearance/domain/repositories/preferences_repository.dart';

class AppearanceUseCases {
  const AppearanceUseCases(this._repository);
  final PreferencesRepository _repository;

  Future<ThemePreference> readTheme() => _repository.readTheme();
  Future<void> saveTheme(ThemePreference value) => _repository.saveTheme(value);
}
