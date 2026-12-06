import 'package:web/web.dart' as web;

import 'token_storage.dart';

class WebSessionTokenStorage implements TokenStorage {
  static const String _storageKey = 'dsm_conecta_admin_access_token';

  String? _memoryFallback;

  @override
  Future<String?> readToken() async {
    try {
      final value = web.window.sessionStorage.getItem(_storageKey);
      if (value != null && value.trim().isNotEmpty) {
        return value.trim();
      }
    } catch (_) {}
    final fallback = _memoryFallback?.trim();
    return (fallback != null && fallback.isNotEmpty) ? fallback : null;
  }

  @override
  Future<void> writeToken(String token) async {
    _memoryFallback = token;
    try {
      web.window.sessionStorage.setItem(_storageKey, token);
    } catch (_) {}
  }

  @override
  Future<void> deleteToken() async {
    _memoryFallback = null;
    try {
      web.window.sessionStorage.removeItem(_storageKey);
    } catch (_) {}
  }
}

TokenStorage createPlatformTokenStorage() => WebSessionTokenStorage();
