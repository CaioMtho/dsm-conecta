import 'dart:async';
import 'dart:convert';

import 'package:client/core/design_system/design_system.dart';
import 'package:client/core/network/api/api_config.dart';
import 'package:client/core/network/api/api_exceptions.dart';
import 'package:client/features/admin/dashboard/export_file_saver.dart';
import 'package:client/features/public_metrics/public_metrics_export_service.dart';
import 'package:client/features/public_metrics/public_metrics_models.dart';
import 'package:client/features/public_metrics/public_metrics_notifier.dart';
import 'package:client/features/public_metrics/public_metrics_repository.dart';
import 'package:client/features/public_metrics/public_metrics_screen.dart';
import 'package:client/features/public_metrics/public_metrics_ws_client.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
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
  final StreamController<dynamic> controller =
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
  Stream<dynamic> get stream => controller.stream;
  @override
  WebSocketSink get sink => _TestWsSink();

  void emitJson(Map<String, Object?> payload) {
    controller.add(jsonEncode(payload));
  }
}

class _FakePublicMetricsRepo implements PublicMetricsRepository {
  final List<MetricsGranularity> fetchedGranularities = [];
  final List<({ExportFormat format, MetricsGranularity granularity})>
      exportedCalls = [];
  List<HistoricalMetricItem> itemsToReturn;
  Object? fetchError;
  Object? exportError;

  _FakePublicMetricsRepo({
    List<HistoricalMetricItem>? items,
    this.fetchError,
    this.exportError,
  }) : itemsToReturn = items ??
            [
              HistoricalMetricItem(
                bucket: DateTime.utc(2026, 12, 5),
                category: 'interacao_tela',
                source: 'app_mobile',
                screenName: '/projetos',
                eventRefId: '',
                quizProfile: '',
                eventCount: 28,
                visitorCountSum: 0,
              ),
              HistoricalMetricItem(
                bucket: DateTime.utc(2026, 12, 6),
                category: 'interacao_tela',
                source: 'app_web',
                screenName: '/matriz',
                eventRefId: '',
                quizProfile: '',
                eventCount: 42,
                visitorCountSum: 0,
              ),
            ];

  @override
  Future<PublicMetricsResponse> fetchPublicMetrics({
    required MetricsGranularity granularity,
    DateTime? from,
    DateTime? to,
  }) async {
    fetchedGranularities.add(granularity);
    if (fetchError != null) {
      throw fetchError!;
    }
    return PublicMetricsResponse(
      granularity: granularity,
      from: DateTime.utc(2026, 11, 6),
      to: DateTime.utc(2026, 12, 6),
      privacyPolicy: const PrivacyPolicyMetadata(
        minGroupSize: 10,
        anonymized: true,
      ),
      items: itemsToReturn,
    );
  }

  @override
  Future<String> exportPublicMetricsRaw({
    required ExportFormat format,
    required MetricsGranularity granularity,
    DateTime? from,
    DateTime? to,
  }) async {
    exportedCalls.add((format: format, granularity: granularity));
    if (exportError != null) {
      throw exportError!;
    }
    return format == ExportFormat.csv
        ? 'bucket,category,event_count\n2026-12-06T00:00:00Z,interacao_tela,42\n'
        : '{"granularity":"${granularity.apiValue}","items":[]}';
  }
}

Map<String, Object?> _snapshotPayload({
  int? activeVisitors = 22,
  bool suppressedBelowThreshold = false,
  int? totalEvents = 190,
  int? standVisitorCount = 44,
  Map<String, int> eventCheckins = const {'feira-dsm': 15},
  List<Map<String, Object>> topContents = const [
    {'screen_name': '/projetos', 'access_count': 64},
    {'screen_name': '/matriz', 'access_count': 32},
  ],
  Map<String, Map<String, Object>> quizDistribution = const {
    'backend_dados': {'count': 14, 'percentage': 56.0},
    'fullstack': {'count': 11, 'percentage': 44.0},
  },
}) {
  return {
    'window': '5m',
    'generated_at': '2026-12-06T18:00:00Z',
    'active_visitors': activeVisitors,
    'suppressed_below_threshold': suppressedBelowThreshold,
    'total_events': totalEvents,
    'stand_visitor_count': standVisitorCount,
    'event_checkins': eventCheckins,
    'top_contents': topContents,
    'quiz_distribution': quizDistribution,
  };
}

void main() {
  Widget buildHarness({
    required _FakePublicMetricsRepo repo,
    required List<_TestWsChannel> channels,
    ThemeData? theme,
    double textScale = 1.0,
    bool wsThrows = false,
  }) {
    final exportService = PublicMetricsExportService(
      repository: repo,
      fileSaver: ({
        required String filename,
        required String mimeType,
        required String content,
      }) async =>
          ExportDeliveryOutcome.downloaded,
    );

    return ProviderScope(
      overrides: [
        publicMetricsRepositoryProvider.overrideWithValue(repo),
        publicMetricsExportServiceProvider.overrideWithValue(exportService),
        publicMetricsWsClientFactoryProvider.overrideWithValue(
          () => PublicMetricsWsClient(
            config: const ApiConfig(apiBaseUrl: 'http://localhost:80'),
            channelFactory: (_) {
              if (wsThrows) {
                throw StateError('WS offline');
              }
              final ch = _TestWsChannel();
              channels.add(ch);
              return ch;
            },
            timerFactory: (_, _) => Timer(const Duration(hours: 1), () {}),
          ),
        ),
      ],
      child: MaterialApp(
        theme: theme ?? AppTheme.light(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
          ),
          child: child!,
        ),
        home: const Scaffold(body: PublicMetricsScreen()),
      ),
    );
  }

  testWidgets(
    'renders aggregated public metrics without auth, switches granularity, exports CSV/JSON and opens Data Dictionary',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = _FakePublicMetricsRepo();
      final channels = <_TestWsChannel>[];

      await tester.pumpWidget(buildHarness(repo: repo, channels: channels));
      await tester.pumpAndSettle();

      channels.single.emitJson({
        'type': 'snapshot',
        'generated_at': '2026-12-06T18:00:00Z',
        'data': _snapshotPayload(),
      });
      await tester.pumpAndSettle();

      expect(find.text('Ao vivo'), findsOneWidget);
      expect(find.text('22'), findsOneWidget);
      expect(find.text('190'), findsOneWidget);
      expect(find.text('44'), findsOneWidget);
      expect(find.text('/projetos'), findsOneWidget);
      expect(find.text('feira-dsm'), findsOneWidget);
      expect(find.byType(PieChart), findsOneWidget);
      expect(find.byType(BarChart), findsWidgets);
      expect(find.byType(LineChart), findsOneWidget);
      expect(find.byKey(const Key('rn08_suppression_card')), findsNothing);

      final hourChip = find.byKey(const Key('public_granularity_chip_hour'));
      await tester.ensureVisible(hourChip);
      await tester.tap(hourChip);
      await tester.pumpAndSettle();
      expect(repo.fetchedGranularities, [
        MetricsGranularity.day,
        MetricsGranularity.hour,
      ]);

      final csvBtn = find.byKey(const Key('public_export_csv_button'));
      await tester.ensureVisible(csvBtn);
      await tester.tap(csvBtn);
      await tester.pumpAndSettle();
      expect(find.textContaining('Download iniciado'), findsOneWidget);

      ScaffoldMessenger.of(tester.element(csvBtn)).hideCurrentSnackBar();
      await tester.pumpAndSettle();

      final jsonBtn = find.byKey(const Key('public_export_json_button'));
      await tester.ensureVisible(jsonBtn);
      await tester.tap(jsonBtn);
      await tester.pumpAndSettle();

      expect(repo.exportedCalls, [
        (format: ExportFormat.csv, granularity: MetricsGranularity.hour),
        (format: ExportFormat.json, granularity: MetricsGranularity.hour),
      ]);
      expect(find.textContaining('Download iniciado'), findsOneWidget);

      ScaffoldMessenger.of(tester.element(jsonBtn)).hideCurrentSnackBar();
      await tester.pumpAndSettle();

      final dictBtn = find.byKey(const Key('open_data_dictionary_button'));
      await tester.ensureVisible(dictBtn);
      await tester.tap(dictBtn);
      await tester.pumpAndSettle();

      final dialogFinder = find.byType(AlertDialog);
      expect(dialogFinder, findsOneWidget);
      expect(
        find.descendant(
          of: dialogFinder,
          matching: find.text('Dicionário de Dados Abertos'),
        ),
        findsOneWidget,
      );
      for (final field in [
        'bucket',
        'category',
        'source',
        'screen_name',
        'event_ref_id',
        'quiz_profile',
        'event_count',
        'visitor_count_sum',
        'avg_duration_seconds',
      ]) {
        expect(
          find.descendant(of: dialogFinder, matching: find.text(field)),
          findsOneWidget,
        );
      }
      for (final standard in [
        'UTF-8',
        'RFC 4180',
        'RFC 8259',
        'ISO 8601',
        'CC BY 4.0',
        'RN08',
        '90 dias',
        '5 anos',
      ]) {
        expect(
          find.descendant(
            of: dialogFinder,
            matching: find.textContaining(standard),
          ),
          findsWidgets,
        );
      }

      await tester.tap(find.byKey(const Key('close_data_dictionary_button')));
      await tester.pumpAndSettle();
      expect(dialogFinder, findsNothing);
    },
  );

  testWidgets(
    'displays RN08 suppression card and hides numeric active visitors when suppressed_below_threshold is true',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = _FakePublicMetricsRepo(items: const []);
      final channels = <_TestWsChannel>[];

      await tester.pumpWidget(buildHarness(repo: repo, channels: channels));
      await tester.pumpAndSettle();

      channels.single.emitJson({
        'type': 'snapshot',
        'generated_at': '2026-12-06T18:00:00Z',
        'data': _snapshotPayload(
          activeVisitors: null,
          suppressedBelowThreshold: true,
          totalEvents: null,
          standVisitorCount: null,
          eventCheckins: const {},
          topContents: const [],
          quizDistribution: const {},
        ),
      });
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('rn08_suppression_card')), findsOneWidget);
      expect(find.textContaining('Suprimido (< 10)'), findsWidgets);
      expect(find.textContaining('10 registros'), findsWidgets);
    },
  );

  testWidgets(
    'displays RN08 suppression card when any aggregated group is empty/suppressed even with >= 10 active visitors',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = _FakePublicMetricsRepo();
      final channels = <_TestWsChannel>[];

      await tester.pumpWidget(buildHarness(repo: repo, channels: channels));
      await tester.pumpAndSettle();

      channels.single.emitJson({
        'type': 'snapshot',
        'generated_at': '2026-12-06T18:00:00Z',
        'data': _snapshotPayload(
          activeVisitors: 16,
          suppressedBelowThreshold: false,
          eventCheckins: const {},
        ),
      });
      await tester.pumpAndSettle();

      expect(find.text('16'), findsOneWidget);
      expect(find.byKey(const Key('rn08_suppression_card')), findsOneWidget);
    },
  );

  testWidgets(
    'gracefully falls back to historical metrics when WS is unavailable and avoids overflow on 360px mobile with TextScaler 2.0 in dark mode',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = _FakePublicMetricsRepo();
      final channels = <_TestWsChannel>[];

      await tester.pumpWidget(
        buildHarness(
          repo: repo,
          channels: channels,
          theme: AppTheme.dark(),
          textScale: 2.0,
          wsThrows: true,
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Reconectando...'), findsOneWidget);
      expect(find.byType(LineChart), findsOneWidget);
    },
  );

  testWidgets(
    'renders presenca_evento and questionario_vocacional from historical fallback when WebSocket is offline',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = _FakePublicMetricsRepo(
        items: [
          HistoricalMetricItem(
            bucket: DateTime.utc(2026, 12, 6),
            category: 'interacao_tela',
            source: 'app_desktop',
            screenName: '/projetos',
            eventRefId: '',
            quizProfile: '',
            eventCount: 25,
            visitorCountSum: 0,
          ),
          HistoricalMetricItem(
            bucket: DateTime.utc(2026, 12, 6),
            category: 'presenca_evento',
            source: 'app_mobile',
            screenName: '',
            eventRefId: 'palestra-ia',
            quizProfile: '',
            eventCount: 15,
            visitorCountSum: 0,
          ),
          HistoricalMetricItem(
            bucket: DateTime.utc(2026, 12, 6),
            category: 'questionario_vocacional',
            source: 'app_web',
            screenName: '',
            eventRefId: '',
            quizProfile: 'backend_dados',
            eventCount: 18,
            visitorCountSum: 0,
          ),
          HistoricalMetricItem(
            bucket: DateTime.utc(2026, 12, 6),
            category: 'questionario_vocacional',
            source: 'app_web',
            screenName: '',
            eventRefId: '',
            quizProfile: 'fullstack',
            eventCount: 12,
            visitorCountSum: 0,
          ),
        ],
      );
      final channels = <_TestWsChannel>[];

      await tester.pumpWidget(
        buildHarness(repo: repo, channels: channels, wsThrows: true),
      );
      await tester.pumpAndSettle();

      expect(find.text('palestra-ia'), findsOneWidget);
      expect(find.text('15 check-in(s)'), findsOneWidget);
      expect(find.byType(PieChart), findsOneWidget);
      expect(find.text('Backend & Dados (18 • 60.0%)'), findsOneWidget);
      expect(find.text('Fullstack Multiplataforma (12 • 40.0%)'), findsOneWidget);
    },
  );

  testWidgets(
    'displays historical API error state and reloads data when retry button is tapped',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = _FakePublicMetricsRepo(
        fetchError: const ServerException(message: 'Falha ao buscar métricas.'),
      );
      final channels = <_TestWsChannel>[];

      await tester.pumpWidget(buildHarness(repo: repo, channels: channels));
      await tester.pumpAndSettle();

      expect(find.text('Falha ao buscar métricas.'), findsOneWidget);
      final retryButton = find.text('Tentar novamente');
      expect(retryButton, findsOneWidget);
      expect(find.byType(LineChart), findsNothing);

      repo.fetchError = null;
      await tester.ensureVisible(retryButton);
      await tester.tap(retryButton);
      await tester.pumpAndSettle();

      expect(repo.fetchedGranularities, [
        MetricsGranularity.day,
        MetricsGranularity.day,
      ]);
      expect(find.text('Falha ao buscar métricas.'), findsNothing);
      expect(find.byType(LineChart), findsOneWidget);
    },
  );

  testWidgets(
    'shows error SnackBar when data export fails',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = _FakePublicMetricsRepo(
        exportError: const ServerException(message: 'Falha na exportação.'),
      );
      final channels = <_TestWsChannel>[];

      await tester.pumpWidget(buildHarness(repo: repo, channels: channels));
      await tester.pumpAndSettle();

      final csvBtn = find.byKey(const Key('public_export_csv_button'));
      await tester.ensureVisible(csvBtn);
      await tester.tap(csvBtn);
      await tester.pumpAndSettle();

      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.text('Falha na exportação.'), findsOneWidget);
    },
  );
}
