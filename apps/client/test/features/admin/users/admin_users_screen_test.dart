import 'dart:async';

import 'package:client/core/design_system/design_system.dart';
import 'package:client/core/navigation/app_routes.dart';
import 'package:client/core/network/api/api_exceptions.dart';
import 'package:client/features/admin/auth/admin_user.dart';
import 'package:client/features/admin/auth/auth_notifier.dart';
import 'package:client/features/admin/auth/auth_repository.dart';
import 'package:client/features/admin/auth/auth_state.dart';
import 'package:client/features/admin/auth/token_storage.dart';
import 'package:client/features/admin/content/admin_content_models.dart';
import 'package:client/features/admin/content/admin_content_repository.dart';
import 'package:client/features/admin/users/admin_users_notifier.dart';
import 'package:client/features/admin/users/admin_users_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

class _FakeAuthRepository implements AuthRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeTokenStorage implements TokenStorage {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _TestAuthNotifier extends AuthNotifier {
  _TestAuthNotifier(
    AuthState initial, {
    required super.ref,
    required super.repository,
    required super.tokenStorage,
  }) {
    state = initial;
  }
}

class _FakeAdminContentRepository implements AdminContentRepository {
  final List<AdminManagedUser> users;
  bool shouldThrowValidation = false;
  int listUsersCalls = 0;
  int? totalOverride;
  Future<AdminPage<AdminManagedUser>> Function(int limit, int offset)?
      onListUsers;
  Future<AdminManagedUser> Function(AdminUserCreateRequest request)?
      onCreateUser;
  Future<AdminManagedUser> Function(String id, AdminUserUpdateRequest request)?
      onUpdateUser;

  _FakeAdminContentRepository({required this.users});

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<AdminPage<AdminManagedUser>> listUsers({
    int limit = 20,
    int offset = 0,
  }) async {
    listUsersCalls++;
    if (onListUsers != null) {
      return onListUsers!(limit, offset);
    }
    return AdminPage<AdminManagedUser>(
      items: List<AdminManagedUser>.from(users),
      total: totalOverride ?? users.length,
      limit: limit,
      offset: offset,
    );
  }

  @override
  Future<AdminManagedUser> createUser(AdminUserCreateRequest request) async {
    if (onCreateUser != null) {
      return onCreateUser!(request);
    }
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
  Future<AdminManagedUser> updateUser(
    String id,
    AdminUserUpdateRequest request,
  ) async {
    if (onUpdateUser != null) {
      return onUpdateUser!(id, request);
    }
    if (shouldThrowValidation) {
      throw const ValidationException(
        message: 'Não é possível desativar a própria conta administrativa.',
      );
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

Widget _buildTestApp({
  required AdminUser user,
  required AdminContentRepository repo,
  TransitionBuilder? builder,
}) {
  return ProviderScope(
    overrides: [
      authNotifierProvider.overrideWith((ref) {
        return _TestAuthNotifier(
          AuthState.authenticated(user: user, token: 'token'),
          ref: ref,
          repository: _FakeAuthRepository(),
          tokenStorage: _FakeTokenStorage(),
        );
      }),
      adminContentRepositoryProvider.overrideWithValue(repo),
    ],
    child: MaterialApp.router(
      theme: AppTheme.light(),
      builder: builder,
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
  );
}

void main() {
  group('AdminUsersNotifier Unit Tests', () {
    test('ignores stale load() responses when a newer request finishes first', () async {
      final firstCompleter = Completer<AdminPage<AdminManagedUser>>();
      final secondCompleter = Completer<AdminPage<AdminManagedUser>>();
      var callCount = 0;

      final fakeRepo = _FakeAdminContentRepository(users: []);
      fakeRepo.onListUsers = (limit, offset) {
        callCount++;
        return callCount == 1
            ? firstCompleter.future
            : secondCompleter.future;
      };

      final notifier = AdminUsersNotifier(repository: fakeRepo);

      final firstFuture = notifier.load(offset: 0);
      final secondFuture = notifier.load(offset: 20);

      final freshUser = AdminManagedUser(
        id: 'fresh',
        email: 'fresh@dsm.com',
        name: 'Fresh User',
        role: AdminRole.editor,
        isActive: true,
        createdAt: DateTime(2026),
      );
      final staleUser = AdminManagedUser(
        id: 'stale',
        email: 'stale@dsm.com',
        name: 'Stale User',
        role: AdminRole.editor,
        isActive: true,
        createdAt: DateTime(2026),
      );

      secondCompleter.complete(
        AdminPage<AdminManagedUser>(
          items: [freshUser],
          total: 21,
          limit: 20,
          offset: 20,
        ),
      );
      await secondFuture;

      firstCompleter.complete(
        AdminPage<AdminManagedUser>(
          items: [staleUser],
          total: 1,
          limit: 20,
          offset: 0,
        ),
      );
      await firstFuture;

      expect(notifier.state.items.map((u) => u.id), ['fresh']);
      expect(notifier.state.offset, 20);
      expect(notifier.state.isLoading, isFalse);
    });

    test('does not mutate state after dispose on pending async calls', () async {
      final loadCompleter = Completer<AdminPage<AdminManagedUser>>();
      final createCompleter = Completer<AdminManagedUser>();
      final updateCompleter = Completer<AdminManagedUser>();

      final repoForLoad = _FakeAdminContentRepository(users: []);
      repoForLoad.onListUsers = (_, _) => loadCompleter.future;
      final loadNotifier = AdminUsersNotifier(repository: repoForLoad);
      final loadFuture = loadNotifier.load();
      loadNotifier.dispose();
      loadCompleter.complete(
        const AdminPage<AdminManagedUser>(
          items: [],
          total: 0,
          limit: 20,
          offset: 0,
        ),
      );
      await loadFuture;

      final repoForCreate = _FakeAdminContentRepository(users: []);
      repoForCreate.onCreateUser = (_) => createCompleter.future;
      final createNotifier = AdminUsersNotifier(repository: repoForCreate);
      final createFuture = createNotifier.createUser(
        const AdminUserCreateRequest(
          name: 'Test User',
          email: 'test@dsm.com',
          password: 'password123',
          role: AdminRole.editor,
        ),
      );
      createNotifier.dispose();
      createCompleter.completeError(
        const ValidationException(message: 'Erro após dispose'),
      );
      expect(await createFuture, isFalse);

      final repoForUpdate = _FakeAdminContentRepository(users: []);
      repoForUpdate.onUpdateUser = (_, _) => updateCompleter.future;
      final updateNotifier = AdminUsersNotifier(repository: repoForUpdate);
      final updateFuture = updateNotifier.updateUser(
        '1',
        const AdminUserUpdateRequest(isActive: false),
      );
      updateNotifier.dispose();
      updateCompleter.complete(
        AdminManagedUser(
          id: '1',
          email: 'u@dsm.com',
          name: 'User',
          role: AdminRole.editor,
          isActive: false,
          createdAt: DateTime(2026),
        ),
      );
      expect(await updateFuture, isFalse);
    });
  });

  group('AdminUsersScreen Widget Tests', () {
    testWidgets(
      'Non-coordinator (editor) sees restricted access message, no management actions, and skips load()',
      (tester) async {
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
          _buildTestApp(user: editorUser, repo: fakeRepo),
        );
        await tester.pumpAndSettle();

        expect(find.text('Acesso restrito à coordenação.'), findsOneWidget);
        expect(find.byKey(const Key('new_admin_user_button')), findsNothing);
        expect(fakeRepo.listUsersCalls, 0);
      },
    );

    testWidgets(
      'Coordinator lists users, creates new user, and toggles user active status',
      (tester) async {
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
          _buildTestApp(user: coordUser, repo: fakeRepo),
        );
        await tester.pumpAndSettle();

        expect(find.text('Editor Two'), findsOneWidget);
        expect(find.byKey(const Key('new_admin_user_button')), findsOneWidget);

        await tester.tap(find.byKey(const Key('new_admin_user_button')));
        await tester.pumpAndSettle();

        expect(find.text('Novo Usuário Administrativo'), findsOneWidget);

        await tester.enterText(find.byType(TextField).at(0), 'New User Name');
        await tester.enterText(find.byType(TextField).at(1), 'newuser@dsm.com');
        await tester.enterText(find.byType(TextField).at(2), 'password123');

        await tester.tap(find.text('Salvar'));
        await tester.pumpAndSettle();

        expect(find.text('New User Name'), findsOneWidget);

        await tester.tap(find.byKey(const Key('toggle_user_active_2')).first);
        await tester.pumpAndSettle();

        expect(find.text('Inativo'), findsOneWidget);
      },
    );

    testWidgets(
      'Self-deactivation protection on own account, dialog self-lock, and 400 error SnackBar contrast',
      (tester) async {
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
        fakeRepo.shouldThrowValidation = true;

        await tester.pumpWidget(
          _buildTestApp(user: coordUser, repo: fakeRepo),
        );
        await tester.pumpAndSettle();

        expect(find.text('Sua conta'), findsOneWidget);
        final toggleSelfButton = tester.widget<DsButton>(
          find.byKey(const Key('toggle_user_active_1')),
        );
        expect(toggleSelfButton.onPressed, isNull);

        await tester.tap(find.byKey(const Key('edit_user_1')));
        await tester.pumpAndSettle();

        expect(
          find.text(
            'Não é possível alterar o próprio papel ou desativar a própria conta.',
          ),
          findsOneWidget,
        );
        final roleField = tester.widget<DropdownButtonFormField<AdminRole>>(
          find.byType(DropdownButtonFormField<AdminRole>),
        );
        expect(roleField.onChanged, isNull);
        final activeSwitch = tester.widget<SwitchListTile>(
          find.widgetWithText(SwitchListTile, 'Usuário ativo'),
        );
        expect(activeSwitch.onChanged, isNull);

        await tester.tap(find.text('Cancelar'));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('toggle_user_active_2')));
        await tester.pumpAndSettle();

        expect(find.byType(SnackBar), findsOneWidget);
        const expectedError =
            'Não é possível desativar a própria conta administrativa.';
        expect(find.text(expectedError), findsOneWidget);

        final snackBar = tester.widget<SnackBar>(find.byType(SnackBar));
        final errorText = tester.widget<Text>(find.text(expectedError));
        final expectedScheme = AppTheme.light().colorScheme;
        expect(snackBar.backgroundColor, expectedScheme.error);
        expect(errorText.style?.color, expectedScheme.onError);
      },
    );

    testWidgets(
      'Form validates trimmed name length (2..120) and rejects whitespace-only passwords',
      (tester) async {
        final coordUser = AdminUser(
          id: '1',
          name: 'Coordinator User',
          email: 'coord@dsm.com',
          role: AdminRole.coordenador,
          isActive: true,
          createdAt: DateTime.now(),
        );

        final fakeRepo = _FakeAdminContentRepository(users: []);

        await tester.pumpWidget(
          _buildTestApp(user: coordUser, repo: fakeRepo),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('new_admin_user_button')));
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField).at(0), ' A ');
        await tester.enterText(find.byType(TextField).at(1), 'valid@dsm.com');
        await tester.enterText(find.byType(TextField).at(2), '        ');

        await tester.tap(find.text('Salvar'));
        await tester.pumpAndSettle();

        expect(
          find.text('O nome deve ter entre 2 e 120 caracteres'),
          findsOneWidget,
        );
        expect(
          find.text('A senha deve ter pelo menos 8 caracteres válidos'),
          findsOneWidget,
        );
        expect(fakeRepo.users, isEmpty);
      },
    );

    testWidgets('No overflow at 360x800 with TextScaler.linear(2.0)', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final coordUser = AdminUser(
        id: '1',
        name: 'Coordinator User',
        email: 'coord@dsm.com',
        role: AdminRole.coordenador,
        isActive: true,
        createdAt: DateTime.now(),
      );

      final fakeRepo = _FakeAdminContentRepository(
        users: [
          AdminManagedUser(
            id: '1',
            email: 'coord@dsm.com',
            name: 'Coordinator User With Long Name',
            role: AdminRole.coordenador,
            isActive: true,
            createdAt: DateTime.now(),
          ),
          AdminManagedUser(
            id: '2',
            email: 'editor.with.long.address@dsm.com',
            name: 'Editor Test',
            role: AdminRole.editor,
            isActive: true,
            createdAt: DateTime.now(),
          ),
        ],
      )..totalOverride = 25;

      await tester.pumpWidget(
        _buildTestApp(
          user: coordUser,
          repo: fakeRepo,
          builder: (context, child) {
            return MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(2.0),
              ),
              child: child!,
            );
          },
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(AdminUsersScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
