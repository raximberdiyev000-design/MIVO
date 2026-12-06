import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Supabase sessiyasini (access/refresh token) Android Keystore bilan himoyalangan
/// xotirada saqlaydi. Standart variant oddiy SharedPreferences ishlatadi.
class SecureLocalStorage extends LocalStorage {
  SecureLocalStorage();

  static const _key = 'mivo_supabase_session';
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> hasAccessToken() async {
    try {
      return await _storage.containsKey(key: _key);
    } catch (_) {
      return false;
    }
  }

  @override
  Future<String?> accessToken() async {
    try {
      return await _storage.read(key: _key);
    } catch (_) {
      // Keystore buzilgan bo'lsa (masalan, zaxiradan tiklangan) — qayta kirish.
      return null;
    }
  }

  @override
  Future<void> removePersistedSession() => _storage.delete(key: _key);

  @override
  Future<void> persistSession(String persistSessionString) =>
      _storage.write(key: _key, value: persistSessionString);
}
