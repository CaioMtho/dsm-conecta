import 'dart:async';

import 'package:client/core/design_system/design_system.dart';
import 'package:client/core/navigation/app_router.dart';
import 'package:client/core/navigation/app_routes.dart';
import 'package:client/core/navigation/telemetry_route_observer.dart';
import 'package:client/core/network/api/api_exceptions.dart';
import 'package:client/core/network/mqtt/mqtt_connection_status.dart';
import 'package:client/core/network/mqtt/mqtt_service.dart';
import 'package:client/core/privacy/privacy_storage.dart';
import 'package:client/core/telemetry/telemetry_dispatcher.dart';
import 'package:client/features/admin/auth/admin_login_screen.dart';
import 'package:client/features/admin/auth/admin_user.dart';
import 'package:client/features/admin/auth/auth_notifier.dart';
import 'package:client/features/admin/auth/auth_repository.dart';
import 'package:client/features/admin/auth/token_storage.dart';
import 'package:client/features/admin/dashboard/dashboard_notifier.dart';
import 'package:client/features/admin/dashboard/metrics_models.dart';
import 'package:client/features/admin/dashboard/metrics_repository.dart';
import 'package:client/features/admin/dashboard/metrics_ws_client.dart';
import 'package:client/core/network/api/api_config.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

class _NoopTelemetryDispatcher extends Fake implements TelemetryDispatcher {
  @override
  Future<bool> dispatchScreenInteraction({
    required String screenName,
    required double durationSeconds,
  }) async =>
      true;
}

class _FakeAuthRepository implements AuthRepository {
  AuthTokenResponse? loginResponse;
  Object? loginError;
  AdminUser? meResponse;
  String? lastEmail;
  String? lastPassword;

  @override
  Future<AuthTokenResponse> login({
    required String email,
    required String password,
  }) async {
    lastEmail = email;
    lastPassword = password;
    if (loginError != null) throw loginError!;
    return loginResponse!;
  }

  @override
  Future<AdminUser> me() async => meResponse!;
}

class _StubMetricsRepository implements MetricsRepository {
  @override
  Future<String> exportMetricsRaw({
    required ExportFormat format,
    required MetricsGranularity granularity,
    DateTime? from,
    DateTime? to,
    bool publicOnly = false,
  }) async =>
      '{}';

  @override
  Future<HistoricalMetricsResponse> fetchHistoricalMetrics({
    required MetricsGranularity granularity,
    DateTime? from,
    DateTime? to,
  }) async {
    return HistoricalMetricsResponse(
      granularity: granularity,
      from: DateTime.utc(2026, 12, 5),
      to: DateTime.utc(2026, 12, 6),
      items: const [],
    );
  }

  @override
  Future<RealtimeSnapshot> fetchRealtimeSnapshot(MetricsWindow window) async {
    return RealtimeSnapshot(
      window: window.apiValue,
      generatedAt: DateTime.utc(2026, 12, 6, 18),
      activeVisitors: 4,
      totalEvents: 10,
      standVisitorCount: 2,
      eventCheckins: const {},
      topContents: const [],
      quizDistribution: const {},
      anomalyStatus: const AnomalyStatus(
        bucketSizeSeconds: 10,
        currentCount: 1,
        movingAverage: 1.0,
        stdDev: 0.0,
        zScore: null,
        threshold: 2.0,
        isAnomaly: false,
      ),
      recentAlerts: const [],
    );
  }
}

class _NoopWsSink implements WebSocketSink {
  final VoidCallback _onClose;

  _NoopWsSink(this._onClose);

  @override
  void add(dynamic data) {}
  @override
  void addError(Object error, [StackTrace? stackTrace]) {}
  @override
  Future<dynamic> addStream(Stream<dynamic> stream) async {}
  @override
  Future<dynamic> close([int? closeCode, String? closeReason]) async {
    _onClose();
  }
  @override
  Future<dynamic> get done => Future<void>.value();
}

class _NoopWsChannel extends Fake implements WebSocketChannel {
  final StreamController<dynamic> _controller =
      StreamController<dynamic>.broadcast();

  @override
  int? get closeCode => null;
  @override
  String? get closeReason => null;
  @override
  String? get protocol => null;
  @override
  Future<void> get ready => Future<void>.value();
  @override
  Stream<dynamic> get stream => _controller.stream;
  @override
  WebSocketSink get sink => _NoopWsSink(() => unawaited(_controller.close()));
}

void main() {
  late SharedPreferences prefs;

  const coordinatorUser = AdminUser(
    id: 'u-coord',
    email: 'coordenacao@fatec.sp.gov.br',
    name: 'Coordenação DSM',
    role: AdminRole.coordenador,
    isActive: true,
  );

  const editorUser = AdminUser(
    id: 'u-editor',
    email: 'editor@fatec.sp.gov.br',
    name: 'Editor DSM',
    role: AdminRole.editor,
    isActive: true,
  );

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  group('AdminLoginScreen', () {
    testWidgets('validates empty fields and displays 401/403 errors', (
      tester,
    ) async {
      final fakeAuthRepo = _FakeAuthRepository()
        ..loginError = const ForbiddenException(
          message: 'HTTPS obrigatório para acesso administrativo.',
        );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            authRepositoryProvider.overrideWithValue(fakeAuthRepo),
            tokenStorageProvider.overrideWithValue(InMemoryTokenStorage()),
            mqttConnectionStatusProvider.overrideWith(
              (ref) => Stream.value(MqttConnectionStatus.connected),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const AdminLoginScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Sessão autenticada com acesso protegido em ambiente seguro.'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('admin_login_submit_button')));
      await tester.pumpAndSettle();
      expect(find.text('Informe um e-mail válido.'), findsOneWidget);
      expect(find.text('Informe sua senha.'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('admin_login_email_field')),
        'coordenacao@fatec.sp.gov.br',
      );
      await tester.enterText(
        find.byKey(const Key('admin_login_password_field')),
        'Admin@DSM2026',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(fakeAuthRepo.lastEmail, 'coordenacao@fatec.sp.gov.br');
      expect(
        find.textContaining('HTTPS obrigatório'),
        findsOneWidget,
      );
    });
  });

  group('Admin Route Guard', () {
    Widget buildGuardedApp({
      required _FakeAuthRepository authRepo,
      required InMemoryTokenStorage tokenStorage,
      required ProviderContainer container,
    }) {
      return UncontrolledProviderScope(
        container: container,
        child: Consumer(
          builder: (context, ref, _) {
            final router = ref.watch(appRouterProvider);
            return MaterialApp.router(
              theme: AppTheme.light(),
              routerConfig: router,
            );
          },
        ),
      );
    }

    ProviderContainer createContainer({
      required _FakeAuthRepository authRepo,
      required InMemoryTokenStorage tokenStorage,
    }) {
      return ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          authRepositoryProvider.overrideWithValue(authRepo),
          tokenStorageProvider.overrideWithValue(tokenStorage),
          metricsRepositoryProvider.overrideWithValue(_StubMetricsRepository()),
          metricsWsClientFactoryProvider.overrideWithValue(
            ({required onAuthFailure}) => MetricsWsClient(
              config: const ApiConfig(apiBaseUrl: 'http://localhost:80'),
              channelFactory: (_) => _NoopWsChannel(),
              onAuthFailure: onAuthFailure,
            ),
          ),
          telemetryRouteObserverProvider.overrideWithValue(
            TelemetryRouteObserver(dispatcher: _NoopTelemetryDispatcher()),
          ),
          mqttConnectionStatusProvider.overrideWith(
            (ref) => Stream.value(MqttConnectionStatus.connected),
          ),
        ],
      );
    }

    testWidgets('redirects unauthenticated /admin/* routes to /admin/login', (
      tester,
    ) async {
      final authRepo = _FakeAuthRepository();
      final tokenStorage = InMemoryTokenStorage();
      final container = createContainer(
        authRepo: authRepo,
        tokenStorage: tokenStorage,
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        buildGuardedApp(
          authRepo: authRepo,
          tokenStorage: tokenStorage,
          container: container,
        ),
      );
      await tester.pumpAndSettle();

      final router = container.read(appRouterProvider);
      router.go(AppRoutes.adminDashboard);
      await tester.pumpAndSettle();

      expect(find.byType(AdminLoginScreen), findsOneWidget);
    });

    testWidgets('blocks editor from /admin/usuarios but allows coordenador', (
      tester,
    ) async {
      final authRepo = _FakeAuthRepository()
        ..loginResponse = const AuthTokenResponse(
          accessToken: 'jwt-editor',
          tokenType: 'bearer',
          expiresIn: 3600,
          user: editorUser,
        );
      final tokenStorage = InMemoryTokenStorage();
      final container = createContainer(
        authRepo: authRepo,
        tokenStorage: tokenStorage,
      );
      addTearDown(container.dispose);

      await container.read(authNotifierProvider.notifier).login(
            email: editorUser.email,
            password: 'Editor@Password2026',
          );

      await tester.pumpWidget(
        buildGuardedApp(
          authRepo: authRepo,
          tokenStorage: tokenStorage,
          container: container,
        ),
      );
      await tester.pumpAndSettle();

      final router = container.read(appRouterProvider);
      router.go(AppRoutes.adminUsers);
      await tester.pumpAndSettle();

      expect(
        router.routerDelegate.currentConfiguration.uri.path,
        AppRoutes.adminDashboard,
      );

      authRepo.loginResponse = const AuthTokenResponse(
        accessToken: 'jwt-coord',
        tokenType: 'bearer',
        expiresIn: 3600,
        user: coordinatorUser,
      );
      await container.read(authNotifierProvider.notifier).logout();
      await container.read(authNotifierProvider.notifier).login(
            email: coordinatorUser.email,
            password: 'Admin@DSM2026',
          );
      router.go(AppRoutes.adminUsers);
      await tester.pumpAndSettle();

      expect(
        router.routerDelegate.currentConfiguration.uri.path,
        AppRoutes.adminUsers,
      );

      router.go(AppRoutes.adminLogin);
      await tester.pumpAndSettle();
      expect(
        router.routerDelegate.currentConfiguration.uri.path,
        AppRoutes.adminDashboard,
      );
    });
  });
}
