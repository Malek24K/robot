import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vimo/core/utils.dart';

/// Non-sensitive UI preferences and explicitly separate OS-backed secrets.
class AppStorage {
  final SharedPreferencesAsync _prefs = SharedPreferencesAsync();
  final FlutterSecureStorage _secure = const FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
  );

  Future<String?> readSecret(String key) => _secure.read(key: 'nuno_$key');
  Future<void> writeSecret(String key, String value) =>
      _secure.write(key: 'nuno_$key', value: value);
  Future<void> deleteSecret(String key) => _secure.delete(key: 'nuno_$key');
  Future<String?> read(String key) => _prefs.getString('nuno_$key');
  Future<void> write(String key, String value) =>
      _prefs.setString('nuno_$key', value);
  Future<Map<String, dynamic>> readJson(String key) async {
    final value = await read(key);
    if (value == null) return {};
    try {
      return asMap(jsonDecode(value));
    } catch (_) {
      return {};
    }
  }

  Future<void> writeJson(String key, Map<String, dynamic> value) =>
      write(key, jsonEncode(value));
}
