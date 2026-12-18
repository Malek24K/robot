import 'package:vimo/features/appearance/domain/entities/theme_preference.dart';
import 'package:vimo/features/appearance/domain/repositories/preferences_repository.dart';
import 'package:vimo/features/appearance/data/datasources/appearance_local_data_source.dart';
import 'package:vimo/features/appearance/data/models/theme_preference_model.dart';

/// Keeps the existing key so a UI upgrade preserves the user's preference.
class PreferencesRepositoryImpl implements PreferencesRepository {
  const PreferencesRepositoryImpl(this._source);
  final AppearanceLocalDataSource _source;

  @override
  Future<ThemePreference> readTheme() async =>
      ThemePreferenceModel.decode(await _source.read());

  @override
  Future<void> saveTheme(ThemePreference preference) =>
      _source.write(ThemePreferenceModel.encode(preference));
}
