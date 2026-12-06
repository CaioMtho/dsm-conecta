import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'token_storage.dart';

class SecureTokenStorage implements TokenStorage {
  static const String _storageKey = 'dsm_conecta_admin_access_token';

  final FlutterSecureStorage _storage;

  SecureTokenStorage({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  @override
  Future<String?> readToken() async {
    try {
      final token = await _storage.read(key: _storageKey);
      if (token == null || token.trim().isEmpty) return null;
      return token.trim();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> writeToken(String token) async {
    await _storage.write(key: _storageKey, value: token);
  }

  @override
  Future<void> deleteToken() async {
    try {
      await _storage.delete(key: _storageKey);
    } catch (_) {}
  }
}

TokenStorage createPlatformTokenStorage() => SecureTokenStorage();
