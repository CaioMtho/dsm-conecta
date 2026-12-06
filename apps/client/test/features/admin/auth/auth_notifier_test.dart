import 'package:client/core/network/api/api_exceptions.dart';
import 'package:client/core/network/api/auth_token_provider.dart';
import 'package:client/features/admin/auth/admin_user.dart';
import 'package:client/features/admin/auth/auth_notifier.dart';
import 'package:client/features/admin/auth/auth_repository.dart';
import 'package:client/features/admin/auth/auth_state.dart';
import 'package:client/features/admin/auth/token_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeAuthRepository implements AuthRepository {
  AuthTokenResponse? loginResponse;
  Object? loginError;
  AdminUser? meResponse;
  Object? meError;
  int loginCalls = 0;
  int meCalls = 0;
  String? lastEmail;
  String? lastPassword;

  @override
  Future<AuthTokenResponse> login({
    required String email,
    required String password,
  }) async {
    loginCalls++;
    lastEmail = email;
    lastPassword = password;
    if (loginError != null) {
      throw loginError!;
    }
    return loginResponse!;
  }

  @override
  Future<AdminUser> me() async {
    meCalls++;
    if (meError != null) {
      throw meError!;
    }
    return meResponse!;
  }
}

void main() {
  const coordinatorUser = AdminUser(
    id: '550e8400-e29b-41d4-a716-446655440000',
    email: 'coordenacao@fatec.sp.gov.br',
    name: 'Coordenação DSM',
    role: AdminRole.coordenador,
    isActive: true,
  );

  const editorUser = AdminUser(
    id: '550e8400-e29b-41d4-a716-446655440001',
    email: 'editor@fatec.sp.gov.br',
    name: 'Editor DSM',
    role: AdminRole.editor,
    isActive: true,
  );

  late _FakeAuthRepository fakeRepo;
  late InMemoryTokenStorage tokenStorage;
  late ProviderContainer container;

  setUp(() {
    fakeRepo = _FakeAuthRepository();
    tokenStorage = InMemoryTokenStorage();
    container = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(fakeRepo),
        tokenStorageProvider.overrideWithValue(tokenStorage),
      ],
    );
  });

  tearDown(() {
    container.dispose();
  });

  group('AuthNotifier', () {
    test('login succeeds, persists token and updates authTokenProvider', () async {
      fakeRepo.loginResponse = const AuthTokenResponse(
        accessToken: 'jwt-valid-token',
        tokenType: 'bearer',
        expiresIn: 3600,
        user: coordinatorUser,
      );

      final notifier = container.read(authNotifierProvider.notifier);
      final ok = await notifier.login(
        email: 'coordenacao@fatec.sp.gov.br',
        password: 'Admin@DSM2026',
      );

      expect(ok, isTrue);
      final state = container.read(authNotifierProvider);
      expect(state.status, AuthStatus.authenticated);
      expect(state.user, coordinatorUser);
      expect(state.isCoordinator, isTrue);
      expect(state.token, 'jwt-valid-token');
      expect(await tokenStorage.readToken(), 'jwt-valid-token');
      expect(container.read(authTokenProvider), 'jwt-valid-token');
    });

    test('login maps 401 and 403 errors clearly without storing token', () async {
      fakeRepo.loginError = const UnauthorizedException(
        message: 'Credenciais inválidas.',
      );

      final notifier = container.read(authNotifierProvider.notifier);
      final ok401 = await notifier.login(
        email: 'bad@fatec.sp.gov.br',
        password: 'wrong',
      );

      expect(ok401, isFalse);
      var state = container.read(authNotifierProvider);
      expect(state.status, AuthStatus.unauthenticated);
      expect(state.errorMessage, contains('Credenciais inválidas'));
      expect(await tokenStorage.readToken(), isNull);
      expect(container.read(authTokenProvider), isNull);

      fakeRepo.loginError = const ForbiddenException(
        message: 'HTTPS obrigatório para acesso administrativo em produção.',
      );
      final ok403 = await notifier.login(
        email: 'coordenacao@fatec.sp.gov.br',
        password: 'Admin@DSM2026',
      );

      expect(ok403, isFalse);
      state = container.read(authNotifierProvider);
      expect(state.status, AuthStatus.unauthenticated);
      expect(state.errorMessage, contains('HTTPS obrigatório'));
    });

    test('restoreSession loads user via /auth/me when token is stored', () async {
      await tokenStorage.writeToken('stored-jwt');
      fakeRepo.meResponse = editorUser;

      final notifier = container.read(authNotifierProvider.notifier);
      await notifier.restoreSession();

      expect(fakeRepo.meCalls, 1);
      final state = container.read(authNotifierProvider);
      expect(state.status, AuthStatus.authenticated);
      expect(state.user, editorUser);
      expect(state.isCoordinator, isFalse);
      expect(container.read(authTokenProvider), 'stored-jwt');
    });

    test('restoreSession skips API call when storage has no token', () async {
      final notifier = container.read(authNotifierProvider.notifier);
      await notifier.restoreSession();

      expect(fakeRepo.meCalls, 0);
      expect(
        container.read(authNotifierProvider).status,
        AuthStatus.unauthenticated,
      );
    });

    test('restoreSession clears token and flags sessionExpired on 401', () async {
      await tokenStorage.writeToken('expired-jwt');
      fakeRepo.meError = const UnauthorizedException();

      final notifier = container.read(authNotifierProvider.notifier);
      await notifier.restoreSession();

      final state = container.read(authNotifierProvider);
      expect(state.status, AuthStatus.unauthenticated);
      expect(state.sessionExpired, isTrue);
      expect(state.errorMessage, isNotNull);
      expect(await tokenStorage.readToken(), isNull);
      expect(container.read(authTokenProvider), isNull);
    });

    test('logout clears token, invokes cleanup hooks and resets state', () async {
      fakeRepo.loginResponse = const AuthTokenResponse(
        accessToken: 'jwt-token',
        tokenType: 'bearer',
        expiresIn: 3600,
        user: coordinatorUser,
      );

      final notifier = container.read(authNotifierProvider.notifier);
      var wsClosedCount = 0;
      notifier.registerBeforeLogoutHook(() => wsClosedCount++);

      await notifier.login(
        email: 'coordenacao@fatec.sp.gov.br',
        password: 'Admin@DSM2026',
      );
      await notifier.logout();

      expect(wsClosedCount, 1);
      final state = container.read(authNotifierProvider);
      expect(state.status, AuthStatus.unauthenticated);
      expect(state.user, isNull);
      expect(state.sessionExpired, isFalse);
      expect(await tokenStorage.readToken(), isNull);
      expect(container.read(authTokenProvider), isNull);
    });

    test('reacts to ApiClient 401 expiration counter with sessionExpired logout', () async {
      fakeRepo.loginResponse = const AuthTokenResponse(
        accessToken: 'jwt-token',
        tokenType: 'bearer',
        expiresIn: 3600,
        user: coordinatorUser,
      );

      final notifier = container.read(authNotifierProvider.notifier);
      await notifier.login(
        email: 'coordenacao@fatec.sp.gov.br',
        password: 'Admin@DSM2026',
      );

      container.read(authSessionExpiredCountProvider.notifier).state++;
      await Future<void>.delayed(Duration.zero);

      final state = container.read(authNotifierProvider);
      expect(state.status, AuthStatus.unauthenticated);
      expect(state.sessionExpired, isTrue);
      expect(state.errorMessage, contains('expir'));
      expect(await tokenStorage.readToken(), isNull);
    });
  });
}
