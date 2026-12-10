import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SecureStorage {
  static const _tokenKey = 'pulsecheck.access_token';
  static const _userKey = 'pulsecheck.user';
  static const _apiBaseUrlKey = 'pulsecheck.api_base_url';

  final FlutterSecureStorage _storage;

  const SecureStorage({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
            );

  Future<void> saveToken(String token) async {
    await _storage.write(key: _tokenKey, value: token);
  }

  Future<String?> readToken() async {
    return _storage.read(key: _tokenKey);
  }

  Future<void> saveUser(Map<String, dynamic> user) async {
    await _storage.write(key: _userKey, value: jsonEncode(user));
  }

  Future<Map<String, dynamic>?> readUser() async {
    final raw = await _storage.read(key: _userKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<void> saveApiBaseUrl(String value) async {
    await _storage.write(key: _apiBaseUrlKey, value: value);
  }

  Future<String?> readApiBaseUrl() async {
    return _storage.read(key: _apiBaseUrlKey);
  }

  Future<void> clearApiBaseUrl() async {
    await _storage.delete(key: _apiBaseUrlKey);
  }

  Future<void> clearSession() async {
    await _storage.delete(key: _tokenKey);
    await _storage.delete(key: _userKey);
  }
}
