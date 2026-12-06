import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api/api_client.dart';
import 'admin_user.dart';

class AuthRepository {
  final ApiClient _apiClient;

  const AuthRepository({required this._apiClient});

  Future<AuthTokenResponse> login({
    required String email,
    required String password,
  }) async {
    final payload = await _apiClient.post(
      '/api/v1/auth/login',
      data: <String, Object?>{
        'email': email.trim(),
        'password': password,
      },
    );
    return AuthTokenResponse.fromJson(
      Map<String, dynamic>.from(payload as Map),
    );
  }

  Future<AdminUser> me() async {
    final payload = await _apiClient.get('/api/v1/auth/me');
    return AdminUser.fromJson(Map<String, dynamic>.from(payload as Map));
  }
}

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository(apiClient: ref.watch(apiClientProvider));
});
