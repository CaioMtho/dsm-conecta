import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:client/core/navigation/app_routes.dart';
import 'package:client/features/admin/auth/admin_user.dart';
import 'package:client/features/admin/auth/auth_notifier.dart';
import 'package:client/features/admin/auth/auth_state.dart';
import 'package:client/features/admin/auth/auth_repository.dart';
import 'package:client/features/admin/auth/token_storage.dart';
import 'package:client/features/admin/shared/admin_scaffold.dart';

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

void main() {
  group('AdminScaffold TDD & Unit Tests', () {
    testWidgets('Verify Usuários destination is visible for coordenador and hidden for editor', (tester) async {
      final coordinatorUser = AdminUser(
        id: '1',
        name: 'Coordenador',
        email: 'coord@test.com',
        role: AdminRole.coordenador,
        isActive: true,
        createdAt: DateTime.now(),
      );

      final editorUser = AdminUser(
        id: '2',
        name: 'Editor',
        email: 'editor@test.com',
        role: AdminRole.editor,
        isActive: true,
        createdAt: DateTime.now(),
      );

      // 1. Desktop (1280x900) - Coordenador should see Usuários
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(size: Size(1280, 900)),
          child: ProviderScope(
            key: const ValueKey('desktop-coordinator'),
            overrides: [
              authNotifierProvider.overrideWith((ref) {
                return _TestAuthNotifier(
                  AuthState.authenticated(user: coordinatorUser, token: 'token'),
                  ref: ref,
                  repository: _FakeAuthRepository(),
                  tokenStorage: _FakeTokenStorage(),
                );
              }),
            ],
            child: MaterialApp.router(
              routerConfig: GoRouter(
                initialLocation: AppRoutes.adminDashboard,
                routes: [
                  GoRoute(
                    path: AppRoutes.adminDashboard,
                    builder: (context, state) => const AdminScaffold(
                      currentRoute: AppRoutes.adminDashboard,
                      title: 'Dashboard',
                      body: Text('Dashboard Body'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.descendant(of: find.byType(NavigationRail), matching: find.text('Usuários')), findsOneWidget);

      // 2. Desktop (1280x900) - Editor should NOT see Usuários in NavigationRail
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(size: Size(1280, 900)),
          child: ProviderScope(
            key: const ValueKey('desktop-editor'),
            overrides: [
              authNotifierProvider.overrideWith((ref) {
                return _TestAuthNotifier(
                  AuthState.authenticated(user: editorUser, token: 'token'),
                  ref: ref,
                  repository: _FakeAuthRepository(),
                  tokenStorage: _FakeTokenStorage(),
                );
              }),
            ],
            child: MaterialApp.router(
              routerConfig: GoRouter(
                initialLocation: AppRoutes.adminDashboard,
                routes: [
                  GoRoute(
                    path: AppRoutes.adminDashboard,
                    builder: (context, state) => const AdminScaffold(
                      currentRoute: AppRoutes.adminDashboard,
                      title: 'Dashboard',
                      body: Text('Dashboard Body'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(NavigationRail), findsOneWidget);
      expect(find.text('Usuários'), findsNothing);

      // 3. Mobile (360x800) - Coordenador should see Usuários in NavigationBar
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(size: Size(360, 800)),
          child: ProviderScope(
            key: const ValueKey('desktop-coordinator'),
            overrides: [
              authNotifierProvider.overrideWith((ref) {
                return _TestAuthNotifier(
                  AuthState.authenticated(user: coordinatorUser, token: 'token'),
                  ref: ref,
                  repository: _FakeAuthRepository(),
                  tokenStorage: _FakeTokenStorage(),
                );
              }),
            ],
            child: MaterialApp.router(
              routerConfig: GoRouter(
                initialLocation: AppRoutes.adminDashboard,
                routes: [
                  GoRoute(
                    path: AppRoutes.adminDashboard,
                    builder: (context, state) => const AdminScaffold(
                      currentRoute: AppRoutes.adminDashboard,
                      title: 'Dashboard',
                      body: Text('Dashboard Body'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.descendant(of: find.byType(NavigationBar), matching: find.text('Usuários')), findsOneWidget);

      // 4. Mobile (360x800) - Editor should NOT see Usuários in NavigationBar
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(size: Size(360, 800)),
          child: ProviderScope(
            key: const ValueKey('desktop-editor'),
            overrides: [
              authNotifierProvider.overrideWith((ref) {
                return _TestAuthNotifier(
                  AuthState.authenticated(user: editorUser, token: 'token'),
                  ref: ref,
                  repository: _FakeAuthRepository(),
                  tokenStorage: _FakeTokenStorage(),
                );
              }),
            ],
            child: MaterialApp.router(
              routerConfig: GoRouter(
                initialLocation: AppRoutes.adminDashboard,
                routes: [
                  GoRoute(
                    path: AppRoutes.adminDashboard,
                    builder: (context, state) => const AdminScaffold(
                      currentRoute: AppRoutes.adminDashboard,
                      title: 'Dashboard',
                      body: Text('Dashboard Body'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.text('Usuários'), findsNothing);
    });

    testWidgets('Verify tapping a destination navigates to its route', (tester) async {
      final coordinatorUser = AdminUser(
        id: '1',
        name: 'Coordenador',
        email: 'coord@test.com',
        role: AdminRole.coordenador,
        isActive: true,
        createdAt: DateTime.now(),
      );

      late GoRouter routerInstance;
      routerInstance = GoRouter(
        initialLocation: AppRoutes.adminDashboard,
        routes: [
          GoRoute(
            path: AppRoutes.adminDashboard,
            builder: (context, state) => const AdminScaffold(
              currentRoute: AppRoutes.adminDashboard,
              title: 'Dashboard',
              body: Text('Dashboard Body'),
            ),
          ),
          GoRoute(
            path: AppRoutes.adminContent,
            builder: (context, state) => const AdminScaffold(
              currentRoute: AppRoutes.adminContent,
              title: 'Conteúdo',
              body: Text('Content Body'),
            ),
          ),
        ],
      );

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(size: Size(1280, 900)),
          child: ProviderScope(
            key: const ValueKey('desktop-coordinator'),
            overrides: [
              authNotifierProvider.overrideWith((ref) {
                return _TestAuthNotifier(
                  AuthState.authenticated(user: coordinatorUser, token: 'token'),
                  ref: ref,
                  repository: _FakeAuthRepository(),
                  tokenStorage: _FakeTokenStorage(),
                );
              }),
            ],
            child: MaterialApp.router(routerConfig: routerInstance),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Dashboard Body'), findsOneWidget);

      // Tap Conteúdo on NavigationRail
      await tester.tap(find.text('Conteúdo'));
      await tester.pumpAndSettle();

      expect(routerInstance.routerDelegate.currentConfiguration.uri.path, AppRoutes.adminContent);
      expect(find.text('Content Body'), findsOneWidget);
    });

    testWidgets('Verify no overflow at 360x800 with TextScaler.linear(2.0)', (tester) async {
      final coordinatorUser = AdminUser(
        id: '1',
        name: 'Coordenador',
        email: 'coord@test.com',
        role: AdminRole.coordenador,
        isActive: true,
        createdAt: DateTime.now(),
      );

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(360, 800),
            textScaler: TextScaler.linear(2.0),
          ),
          child: ProviderScope(
            key: const ValueKey('desktop-coordinator'),
            overrides: [
              authNotifierProvider.overrideWith((ref) {
                return _TestAuthNotifier(
                  AuthState.authenticated(user: coordinatorUser, token: 'token'),
                  ref: ref,
                  repository: _FakeAuthRepository(),
                  tokenStorage: _FakeTokenStorage(),
                );
              }),
            ],
            child: MaterialApp.router(
              routerConfig: GoRouter(
                initialLocation: AppRoutes.adminDashboard,
                routes: [
                  GoRoute(
                    path: AppRoutes.adminDashboard,
                    builder: (context, state) => const AdminScaffold(
                      currentRoute: AppRoutes.adminDashboard,
                      title: 'Dashboard Analítico de Métricas e Acessos do Sistema',
                      subtitle: 'Administrador • admin@dsm.com',
                      body: SingleChildScrollView(
                        child: Column(
                          children: [
                            Text('Conteúdo longo com text scale 2.0'),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(AdminScaffold), findsOneWidget);
    });
  });
}
