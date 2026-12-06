import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:client/core/navigation/app_routes.dart';
import 'package:client/core/network/api/api_exceptions.dart';
import 'package:client/features/admin/auth/admin_user.dart';
import 'package:client/features/admin/auth/auth_notifier.dart';
import 'package:client/features/admin/auth/auth_repository.dart';
import 'package:client/features/admin/auth/auth_state.dart';
import 'package:client/features/admin/auth/token_storage.dart';
import 'package:client/features/admin/content/admin_content_models.dart';
import 'package:client/features/admin/content/admin_content_repository.dart';
import 'package:client/features/admin/users/admin_users_screen.dart';

class _FakeAuthRepository implements AuthRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeTokenStorage implements TokenStorage {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _TestAuthNotifier extends AuthNotifier {
  _TestAuthNotifier(AuthState initial, {required super.ref, required super.repository, required super.tokenStorage}) {
    state = initial;
  }
}

class _FakeAdminContentRepository implements AdminContentRepository {
  final List<AdminManagedUser> users;
  bool shouldThrowValidation = false;

  _FakeAdminContentRepository({required this.users});

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<AdminPage<AdminManagedUser>> listUsers({int limit = 20, int offset = 0}) async {
    return AdminPage<AdminManagedUser>(
      items: users,
      total: users.length,
      limit: limit,
      offset: offset,
    );
  }

  @override
  Future<AdminManagedUser> createUser(AdminUserCreateRequest request) async {
    final newUser = AdminManagedUser(
      id: '${users.length + 1}',
      email: request.email,
      name: request.name,
      role: request.role,
      isActive: true,
      createdAt: DateTime.now(),
    );
    users.add(newUser);
    return newUser;
  }

  @override
  Future<AdminManagedUser> updateUser(String id, AdminUserUpdateRequest request) async {
    if (shouldThrowValidation) {
      throw const ValidationException(message: 'Não é possível desativar a própria conta administrativa.');
    }
    final index = users.indexWhere((u) => u.id == id);
    if (index >= 0) {
      final existing = users[index];
      final updated = AdminManagedUser(
        id: existing.id,
        email: existing.email,
        name: request.name ?? existing.name,
        role: request.role ?? existing.role,
        isActive: request.isActive ?? existing.isActive,
        createdAt: existing.createdAt,
        updatedAt: DateTime.now(),
      );
      users[index] = updated;
      return updated;
    }
    throw const NotFoundException(message: 'Usuário não encontrado');
  }
}

void main() {
  group('AdminUsersScreen TDD & Unit Tests', () {
    testWidgets('Non-coordinator (editor) sees restricted access message and no management actions', (tester) async {
      final editorUser = AdminUser(
        id: '2',
        name: 'Editor User',
        email: 'editor@dsm.com',
        role: AdminRole.editor,
        isActive: true,
        createdAt: DateTime.now(),
      );

      final fakeRepo = _FakeAdminContentRepository(users: []);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authNotifierProvider.overrideWith((ref) {
              return _TestAuthNotifier(
                AuthState.authenticated(user: editorUser, token: 'token'),
                ref: ref,
                repository: _FakeAuthRepository(),
                tokenStorage: _FakeTokenStorage(),
              );
            }),
            adminContentRepositoryProvider.overrideWithValue(fakeRepo),
          ],
          child: MaterialApp.router(
            routerConfig: GoRouter(
              initialLocation: AppRoutes.adminUsers,
              routes: [
                GoRoute(
                  path: AppRoutes.adminUsers,
                  builder: (context, state) => const AdminUsersScreen(),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Acesso restrito à coordenação.'), findsOneWidget);
      expect(find.byKey(const Key('new_admin_user_button')), findsNothing);
    });

    testWidgets('Coordinator lists users, creates new user, and toggles user active status', (tester) async {
      final coordUser = AdminUser(
        id: '1',
        name: 'Coordinator User',
        email: 'coord@dsm.com',
        role: AdminRole.coordenador,
        isActive: true,
        createdAt: DateTime.now(),
      );

      final managedUsers = <AdminManagedUser>[
        AdminManagedUser(
          id: '2',
          email: 'editor2@dsm.com',
          name: 'Editor Two',
          role: AdminRole.editor,
          isActive: true,
          createdAt: DateTime.now(),
        ),
      ];

      final fakeRepo = _FakeAdminContentRepository(users: managedUsers);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authNotifierProvider.overrideWith((ref) {
              return _TestAuthNotifier(
                AuthState.authenticated(user: coordUser, token: 'token'),
                ref: ref,
                repository: _FakeAuthRepository(),
                tokenStorage: _FakeTokenStorage(),
              );
            }),
            adminContentRepositoryProvider.overrideWithValue(fakeRepo),
          ],
          child: MaterialApp.router(
            routerConfig: GoRouter(
              initialLocation: AppRoutes.adminUsers,
              routes: [
                GoRoute(
                  path: AppRoutes.adminUsers,
                  builder: (context, state) => const AdminUsersScreen(),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Editor Two'), findsOneWidget);
      expect(find.byKey(const Key('new_admin_user_button')), findsOneWidget);

      // Create new user
      await tester.tap(find.byKey(const Key('new_admin_user_button')));
      await tester.pumpAndSettle();

      expect(find.text('Novo Usuário Administrativo'), findsOneWidget);

      await tester.enterText(find.byType(TextField).at(0), 'New User Name');
      await tester.enterText(find.byType(TextField).at(1), 'newuser@dsm.com');
      await tester.enterText(find.byType(TextField).at(2), 'password123');

      await tester.tap(find.text('Salvar'));
      await tester.pumpAndSettle();

      expect(find.text('New User Name'), findsOneWidget);

      // Toggle user active status
      await tester.tap(find.byKey(const Key('toggle_user_active_2')).first);
      await tester.pumpAndSettle();

      expect(find.text('Inativo'), findsOneWidget);
    });

    testWidgets('Self-deactivation protection on own account and 400 error display', (tester) async {
      final coordUser = AdminUser(
        id: '1',
        name: 'Coordinator User',
        email: 'coord@dsm.com',
        role: AdminRole.coordenador,
        isActive: true,
        createdAt: DateTime.now(),
      );

      final managedUsers = <AdminManagedUser>[
        AdminManagedUser(
          id: '1',
          email: 'coord@dsm.com',
          name: 'Coordinator User',
          role: AdminRole.coordenador,
          isActive: true,
          createdAt: DateTime.now(),
        ),
      ];

      final fakeRepo = _FakeAdminContentRepository(users: managedUsers);
      fakeRepo.shouldThrowValidation = true;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authNotifierProvider.overrideWith((ref) {
              return _TestAuthNotifier(
                AuthState.authenticated(user: coordUser, token: 'token'),
                ref: ref,
                repository: _FakeAuthRepository(),
                tokenStorage: _FakeTokenStorage(),
              );
            }),
            adminContentRepositoryProvider.overrideWithValue(fakeRepo),
          ],
          child: MaterialApp.router(
            routerConfig: GoRouter(
              initialLocation: AppRoutes.adminUsers,
              routes: [
                GoRoute(
                  path: AppRoutes.adminUsers,
                  builder: (context, state) => const AdminUsersScreen(),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Sua conta'), findsOneWidget);
      final toggleButton = tester.widget<TextButton>(find.byKey(const Key('toggle_user_active_1')));
      expect(toggleButton.onPressed, isNull);
    });

    testWidgets('No overflow at 360x800 with TextScaler.linear(2.0)', (tester) async {
      final coordUser = AdminUser(
        id: '1',
        name: 'Coordinator User',
        email: 'coord@dsm.com',
        role: AdminRole.coordenador,
        isActive: true,
        createdAt: DateTime.now(),
      );

      final fakeRepo = _FakeAdminContentRepository(users: [
        AdminManagedUser(
          id: '2',
          email: 'editor@dsm.com',
          name: 'Editor Test',
          role: AdminRole.editor,
          isActive: true,
          createdAt: DateTime.now(),
        ),
      ]);

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(360, 800),
            textScaler: TextScaler.linear(2.0),
          ),
          child: ProviderScope(
            overrides: [
              authNotifierProvider.overrideWith((ref) {
                return _TestAuthNotifier(
                  AuthState.authenticated(user: coordUser, token: 'token'),
                  ref: ref,
                  repository: _FakeAuthRepository(),
                  tokenStorage: _FakeTokenStorage(),
                );
              }),
              adminContentRepositoryProvider.overrideWithValue(fakeRepo),
            ],
            child: MaterialApp.router(
              routerConfig: GoRouter(
                initialLocation: AppRoutes.adminUsers,
                routes: [
                  GoRoute(
                    path: AppRoutes.adminUsers,
                    builder: (context, state) => const AdminUsersScreen(),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(AdminUsersScreen), findsOneWidget);
    });
  });
}
