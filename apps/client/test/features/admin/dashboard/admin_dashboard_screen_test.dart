import 'dart:async';
import 'dart:convert';

import 'package:client/core/design_system/design_system.dart';
import 'package:client/core/network/api/api_config.dart';
import 'package:client/core/network/mqtt/mqtt_connection_status.dart';
import 'package:client/core/network/mqtt/mqtt_service.dart';
import 'package:client/core/privacy/privacy_storage.dart';
import 'package:client/features/admin/auth/admin_user.dart';
import 'package:client/features/admin/auth/auth_notifier.dart';
import 'package:client/features/admin/auth/auth_repository.dart';
import 'package:client/features/admin/auth/token_storage.dart';
import 'package:client/features/admin/dashboard/admin_dashboard_screen.dart';
import 'package:client/features/admin/dashboard/dashboard_notifier.dart';
import 'package:client/features/admin/dashboard/metrics_export_service.dart';
import 'package:client/features/admin/dashboard/metrics_models.dart';
import 'package:client/features/admin/dashboard/metrics_repository.dart';
import 'package:client/features/admin/dashboard/metrics_ws_client.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

class _TestWsSink implements WebSocketSink {
  @override
  void add(dynamic data) {}
  @override
  void addError(Object error, [StackTrace? stackTrace]) {}
  @override
  Future<dynamic> addStream(Stream<dynamic> stream) async {}
  @override
  Future<dynamic> close([int? closeCode, String? closeReason]) async {}
  @override
  Future<dynamic> get done => Future<void>.value();
}

class _TestWsChannel extends Fake implements WebSocketChannel {
  final StreamController<dynamic> controller = StreamController<dynamic>.broadcast();

  @override
  int? get closeCode => null;
  @override
  String? get closeReason => null;
  @override
  String? get protocol => null;
  @override
  Future<void> get ready => Future<void>.value();
  @override
  Stream<dynamic> get stream => controller.stream;
  @override
  WebSocketSink get sink => _TestWsSink();

  void emitJson(Map<String, Object?> payload) {
    controller.add(jsonEncode(payload));
  }
}

class _FakeAuthRepo implements AuthRepository {
  @override
  Future<AuthTokenResponse> login({
    required String email,
    required String password,
  }) async {
    return const AuthTokenResponse(
      accessToken: 'jwt-admin',
      tokenType: 'bearer',
      expiresIn: 3600,
      user: AdminUser(
        id: 'u-1',
        email: 'coordenacao@fatec.sp.gov.br',
        name: 'Coordenação DSM',
        role: AdminRole.coordenador,
        isActive: true,
      ),
    );
  }

  @override
  Future<AdminUser> me() async => (await login(email: '', password: '')).user;
}

class _FakeMetricsRepo implements MetricsRepository {
  final List<MetricsWindow> fetchedWindows = [];
  final List<ExportFormat> exportedFormats = [];
  bool? lastExportPublicOnly;

  @override
  Future<RealtimeSnapshot> fetchRealtimeSnapshot(MetricsWindow window) async {
    fetchedWindows.add(window);
    return RealtimeSnapshot(
      window: window.apiValue,
      generatedAt: DateTime.utc(2026, 12, 6, 18),
      activeVisitors: 24,
      totalEvents: 310,
      standVisitorCount: 52,
      eventCheckins: const {'feira-tecnologica': 19},
      topContents: const [
        TopContentItem(screenName: '/projetos', accessCount: 88),
        TopContentItem(screenName: '/matriz', accessCount: 41),
      ],
      quizDistribution: const {
        'backend_dados': QuizProfileMetric(count: 14, percentage: 56.0),
        'fullstack': QuizProfileMetric(count: 11, percentage: 44.0),
      },
      anomalyStatus: const AnomalyStatus(
        bucketSizeSeconds: 10,
        currentCount: 5,
        movingAverage: 4.0,
        stdDev: 1.0,
        zScore: 1.0,
        threshold: 2.0,
        isAnomaly: false,
      ),
      recentAlerts: const [],
    );
  }

  @override
  Future<HistoricalMetricsResponse> fetchHistoricalMetrics({
    required MetricsGranularity granularity,
    DateTime? from,
    DateTime? to,
  }) async {
    return HistoricalMetricsResponse(
      granularity: granularity,
      from: DateTime.utc(2026, 12, 5, 18),
      to: DateTime.utc(2026, 12, 6, 18),
      items: [
        HistoricalMetricItem(
          bucket: DateTime.utc(2026, 12, 6, 15),
          category: 'interacao_tela',
          source: 'app_mobile',
          screenName: '/projetos',
          eventRefId: '',
          quizProfile: '',
          eventCount: 25,
          visitorCountSum: 0,
        ),
        HistoricalMetricItem(
          bucket: DateTime.utc(2026, 12, 6, 16),
          category: 'interacao_tela',
          source: 'app_web',
          screenName: '/matriz',
          eventRefId: '',
          quizProfile: '',
          eventCount: 40,
          visitorCountSum: 0,
        ),
      ],
    );
  }

  @override
  Future<String> exportMetricsRaw({
    required ExportFormat format,
    required MetricsGranularity granularity,
    DateTime? from,
    DateTime? to,
    bool publicOnly = false,
  }) async {
    exportedFormats.add(format);
    lastExportPublicOnly = publicOnly;
    return format == ExportFormat.csv
        ? 'bucket,event_count\n2026-12-06T16:00:00Z,40\n'
        : '{"items":[]}';
  }
}

void main() {
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  testWidgets(
    'renders KPIs, charts, window switch, anomaly alert banner and CSV/JSON export',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final fakeMetricsRepo = _FakeMetricsRepo();
      final wsUris = <Uri>[];
      final wsChannels = <_TestWsChannel>[];

      final exportService = MetricsExportService(
        repository: fakeMetricsRepo,
        fileSaver: ({
          required String filename,
          required String mimeType,
          required String content,
        }) async =>
            ExportDeliveryOutcome.savedOrShared,
      );

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          authRepositoryProvider.overrideWithValue(_FakeAuthRepo()),
          tokenStorageProvider.overrideWithValue(InMemoryTokenStorage()),
          metricsRepositoryProvider.overrideWithValue(fakeMetricsRepo),
          metricsExportServiceProvider.overrideWithValue(exportService),
          metricsWsClientFactoryProvider.overrideWithValue(
            ({required onAuthFailure}) => MetricsWsClient(
              config: const ApiConfig(apiBaseUrl: 'http://localhost:80'),
              channelFactory: (uri) {
                wsUris.add(uri);
                final ch = _TestWsChannel();
                wsChannels.add(ch);
                return ch;
              },
              onAuthFailure: onAuthFailure,
            ),
          ),
          mqttConnectionStatusProvider.overrideWith(
            (ref) => Stream.value(MqttConnectionStatus.connected),
          ),
        ],
      );
      addTearDown(container.dispose);

      await container.read(authNotifierProvider.notifier).login(
            email: 'coordenacao@fatec.sp.gov.br',
            password: 'Admin@DSM2026',
          );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const AdminDashboardScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Dashboard Analítico'), findsOneWidget);
      expect(find.text('Conteúdos Mais Acessados'), findsOneWidget);
      expect(find.text('Distribuição do Quiz Vocacional'), findsOneWidget);
      expect(find.text('Presenças por Evento'), findsOneWidget);
      expect(find.text('Ao vivo'), findsOneWidget);
      expect(find.text('Coordenador'), findsOneWidget);
      expect(find.text('24'), findsOneWidget);
      expect(find.text('310'), findsOneWidget);
      expect(find.text('52'), findsOneWidget);
      expect(find.text('/projetos'), findsOneWidget);
      expect(find.byType(PieChart), findsOneWidget);

      await tester.tap(find.text('15 min'));
      await tester.pumpAndSettle();
      expect(wsUris.last.queryParameters['window'], '15m');

      wsChannels.last.emitJson({
        'type': 'anomaly_alert',
        'generated_at': '2026-12-06T18:05:00Z',
        'alert': {
          'alert_id': 'anom-42',
          'detected_at': '2026-12-06T18:05:00Z',
          'window': '15m',
          'bucket_size_seconds': 10,
          'current_count': 64,
          'moving_average': 8.5,
          'std_dev': 3.2,
          'z_score': 17.34,
          'threshold': 2.0,
          'reason': 'zscore_exceeded',
        },
      });
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('anomaly_alert_anom-42')), findsOneWidget);
      expect(find.textContaining('Pico estatístico'), findsWidgets);
      expect(find.textContaining('17.34'), findsOneWidget);

      await tester.tap(find.byKey(const Key('dismiss_alert_anom-42')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('anomaly_alert_anom-42')), findsNothing);

      await tester.tap(find.byKey(const Key('dashboard_tab_historical')));
      await tester.pumpAndSettle();

      expect(
        find.text('Agregação contínua de métricas (por hora ou por dia)'),
        findsOneWidget,
      );
      expect(find.text('Exportação de Métricas Agregadas'), findsOneWidget);
      expect(find.text('Apenas dados públicos anonimizados'), findsOneWidget);
      expect(find.byType(LineChart), findsOneWidget);

      await tester.tap(find.byKey(const Key('export_public_only_switch')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('export_csv_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('export_json_button')));
      await tester.pumpAndSettle();

      expect(fakeMetricsRepo.exportedFormats, [
        ExportFormat.csv,
        ExportFormat.json,
      ]);
      expect(fakeMetricsRepo.lastExportPublicOnly, isTrue);
    },
  );

  testWidgets(
    'renders without overflow at 360px mobile width with TextScaler 2.0',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final fakeMetricsRepo = _FakeMetricsRepo();
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          authRepositoryProvider.overrideWithValue(_FakeAuthRepo()),
          tokenStorageProvider.overrideWithValue(InMemoryTokenStorage()),
          metricsRepositoryProvider.overrideWithValue(fakeMetricsRepo),
          metricsWsClientFactoryProvider.overrideWithValue(
            ({required onAuthFailure}) => MetricsWsClient(
              config: const ApiConfig(apiBaseUrl: 'http://localhost:80'),
              channelFactory: (_) => _TestWsChannel(),
              onAuthFailure: onAuthFailure,
            ),
          ),
          mqttConnectionStatusProvider.overrideWith(
            (ref) => Stream.value(MqttConnectionStatus.connected),
          ),
        ],
      );
      addTearDown(container.dispose);

      await container.read(authNotifierProvider.notifier).login(
            email: 'coordenacao@fatec.sp.gov.br',
            password: 'Admin@DSM2026',
          );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.light(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(2.0),
              ),
              child: child!,
            ),
            home: const AdminDashboardScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Ao vivo'), findsOneWidget);
      expect(find.text('Coordenador'), findsOneWidget);
    },
  );
}
