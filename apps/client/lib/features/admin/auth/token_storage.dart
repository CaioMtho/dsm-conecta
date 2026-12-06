import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'token_storage_stub.dart'
    if (dart.library.io) 'token_storage_io.dart'
    if (dart.library.js_interop) 'token_storage_web.dart';

abstract interface class TokenStorage {
  Future<String?> readToken();
  Future<void> writeToken(String token);
  Future<void> deleteToken();
}

class InMemoryTokenStorage implements TokenStorage {
  String? _token;

  InMemoryTokenStorage({String? initialToken}) : _token = initialToken;

  @override
  Future<String?> readToken() async => _token;

  @override
  Future<void> writeToken(String token) async {
    _token = token;
  }

  @override
  Future<void> deleteToken() async {
    _token = null;
  }
}

final tokenStorageProvider = Provider<TokenStorage>(
  (ref) => createPlatformTokenStorage(),
);
