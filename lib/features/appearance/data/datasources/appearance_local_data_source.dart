import 'package:vimo/core/storage/app_storage.dart';

class AppearanceLocalDataSource {
  const AppearanceLocalDataSource(this._storage);
  final AppStorage _storage;

  // Preserve the installed app's key across the architecture migration.
  static const _key = 'appearance_mode';
  Future<String?> read() => _storage.read(_key);
  Future<void> write(String value) => _storage.write(_key, value);
}
