import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api/api_exceptions.dart';
import '../../../core/network/api/auth_token_provider.dart';
import 'auth_repository.dart';
import 'auth_state.dart';
import 'token_storage.dart';

class AuthNotifier extends StateNotifier<AuthState> {
  final Ref ref;
  final AuthRepository repository;
  final TokenStorage tokenStorage;
  final List<VoidCallback> _beforeLogoutHooks = <VoidCallback>[];
  ProviderSubscription<int>? _sessionExpiredSub;
  bool _isHandlingLogout = false;

  AuthNotifier({
    required this.ref,
    required this.repository,
    required this.tokenStorage,
  }) : super(const AuthState.initial()) {
    _sessionExpiredSub = ref.listen<int>(
      authSessionExpiredCountProvider,
      (previous, next) {
        if (next > (previous ?? 0) &&
            state.status == AuthStatus.authenticated &&
            !_isHandlingLogout) {
          unawaited(logout(sessionExpired: true));
        }
      },
    );
  }

  VoidCallback registerBeforeLogoutHook(VoidCallback hook) {
    _beforeLogoutHooks.add(hook);
    return () => _beforeLogoutHooks.remove(hook);
  }

  Future<void> restoreSession() async {
    if (state.status == AuthStatus.restoring ||
        state.status == AuthStatus.authenticated) {
      return;
    }

    state = state.copyWith(
      status: AuthStatus.restoring,
      errorMessage: null,
      sessionExpired: false,
    );

    final storedToken = await tokenStorage.readToken();
    if (storedToken == null || storedToken.isEmpty) {
      ref.read(authTokenProvider.notifier).state = null;
      state = const AuthState.unauthenticated();
      return;
    }

    ref.read(authTokenProvider.notifier).state = storedToken;
    try {
      final user = await repository.me();
      state = AuthState.authenticated(user: user, token: storedToken);
    } on UnauthorizedException {
      await _clearTokenAndHooks();
      state = const AuthState.unauthenticated(
        sessionExpired: true,
        errorMessage: 'Sua sessão expirou. Faça login novamente.',
      );
    } on ApiException catch (error) {
      await _clearTokenAndHooks();
      state = AuthState.unauthenticated(
        errorMessage: _mapErrorMessage(error),
      );
    } catch (_) {
      await _clearTokenAndHooks();
      state = const AuthState.unauthenticated(
        errorMessage: 'Não foi possível restaurar a sessão administrativa.',
      );
    }
  }

  Future<bool> login({
    required String email,
    required String password,
  }) async {
    state = state.copyWith(
      status: AuthStatus.authenticating,
      errorMessage: null,
      sessionExpired: false,
    );

    try {
      final response = await repository.login(
        email: email,
        password: password,
      );
      await tokenStorage.writeToken(response.accessToken);
      ref.read(authTokenProvider.notifier).state = response.accessToken;
      state = AuthState.authenticated(
        user: response.user,
        token: response.accessToken,
      );
      return true;
    } on ApiException catch (error) {
      await tokenStorage.deleteToken();
      ref.read(authTokenProvider.notifier).state = null;
      state = AuthState.unauthenticated(
        errorMessage: _mapErrorMessage(error),
      );
      return false;
    } catch (_) {
      await tokenStorage.deleteToken();
      ref.read(authTokenProvider.notifier).state = null;
      state = const AuthState.unauthenticated(
        errorMessage: 'Erro inesperado ao autenticar. Tente novamente.',
      );
      return false;
    }
  }

  Future<void> logout({
    bool sessionExpired = false,
    String? reason,
  }) async {
    if (_isHandlingLogout) return;
    _isHandlingLogout = true;
    try {
      await _clearTokenAndHooks();
      state = AuthState.unauthenticated(
        sessionExpired: sessionExpired,
        errorMessage: reason ??
            (sessionExpired
                ? 'Sua sessão expirou. Faça login novamente.'
                : null),
      );
    } finally {
      _isHandlingLogout = false;
    }
  }

  void clearError() {
    if (state.errorMessage != null || state.sessionExpired) {
      state = state.copyWith(errorMessage: null, sessionExpired: false);
    }
  }

  Future<void> _clearTokenAndHooks() async {
    for (final hook in List<VoidCallback>.of(_beforeLogoutHooks)) {
      try {
        hook();
      } catch (_) {}
    }
    ref.read(authTokenProvider.notifier).state = null;
    await tokenStorage.deleteToken();
  }

  String _mapErrorMessage(ApiException error) {
    return switch (error) {
      UnauthorizedException() => error.message.isNotEmpty
          ? error.message
          : 'Credenciais inválidas. Verifique seu e-mail e senha.',
      ForbiddenException() => error.message.isNotEmpty
          ? error.message
          : 'Acesso administrativo bloqueado (verifique HTTPS em produção ou permissões).',
      NetworkOfflineException() => error.message,
      ValidationException() => error.message,
      _ => error.message,
    };
  }

  @override
  void dispose() {
    _sessionExpiredSub?.close();
    _beforeLogoutHooks.clear();
    super.dispose();
  }
}

final authNotifierProvider =
    StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  return AuthNotifier(
    ref: ref,
    repository: ref.watch(authRepositoryProvider),
    tokenStorage: ref.watch(tokenStorageProvider),
  );
});

class AuthRouterRefreshListenable extends ChangeNotifier {
  late final ProviderSubscription<AuthState> _sub;

  AuthRouterRefreshListenable(Ref ref) {
    _sub = ref.listen<AuthState>(authNotifierProvider, (_, _) {
      notifyListeners();
    });
  }

  @override
  void dispose() {
    _sub.close();
    super.dispose();
  }
}

final authRouterRefreshListenableProvider =
    Provider<AuthRouterRefreshListenable>((ref) {
  final listenable = AuthRouterRefreshListenable(ref);
  ref.onDispose(listenable.dispose);
  return listenable;
});
