import 'dart:convert';
import 'package:vimo/core/storage/app_storage.dart';

class MemoryStorage implements AppStorage {
  final values = <String, String>{};
  final secrets = <String, String>{};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async => values[key] = value;
  @override
  Future<String?> readSecret(String key) async => secrets[key];
  @override
  Future<void> writeSecret(String key, String value) async =>
      secrets[key] = value;
  @override
  Future<void> deleteSecret(String key) async => secrets.remove(key);
  @override
  Future<Map<String, dynamic>> readJson(String key) async => values[key] == null
      ? {}
      : Map<String, dynamic>.from(jsonDecode(values[key]!) as Map);
  @override
  Future<void> writeJson(String key, Map<String, dynamic> value) async =>
      values[key] = jsonEncode(value);
}
