import 'dart:async';

import 'package:client/core/cache/cached_result.dart';
import 'package:client/core/design_system/design_system.dart';
import 'package:client/core/navigation/app_shell.dart';
import 'package:client/core/network/api/api_config.dart';
import 'package:client/core/network/mqtt/mqtt_connection_status.dart';
import 'package:client/core/network/mqtt/mqtt_service.dart';
import 'package:client/core/privacy/privacy_storage.dart';
import 'package:client/features/privacy/consent_dialog.dart';
import 'package:client/features/admin/auth/admin_login_screen.dart';
import 'package:client/features/admin/auth/admin_user.dart';
import 'package:client/features/admin/auth/auth_repository.dart';
import 'package:client/features/admin/auth/token_storage.dart';
import 'package:client/features/admin/dashboard/admin_dashboard_screen.dart';
import 'package:client/features/admin/dashboard/dashboard_notifier.dart';
import 'package:client/features/admin/dashboard/metrics_models.dart';
import 'package:client/features/admin/dashboard/metrics_repository.dart';
import 'package:client/features/admin/dashboard/metrics_ws_client.dart';
import 'package:client/features/public_content/data/public_content_models.dart';
import 'package:client/features/public_content/data/public_content_repository.dart';
import 'package:client/features/public_content/presentation/contact_faq_screen.dart';
import 'package:client/features/public_content/presentation/course_home_screen.dart';
import 'package:client/features/public_content/presentation/curriculum_screen.dart';
import 'package:client/features/public_content/presentation/event_detail_screen.dart';
import 'package:client/features/public_content/presentation/events_screen.dart';
import 'package:client/features/public_content/presentation/project_detail_screen.dart';
import 'package:client/features/public_content/presentation/projects_screen.dart';
import 'package:client/features/public_content/presentation/testimonials_screen.dart';
import 'package:client/features/settings/settings_screen.dart';
import 'package:client/features/visitor_interactions/data/visitor_interaction_models.dart';
import 'package:client/features/visitor_interactions/data/visitor_interactions_repository.dart';
import 'package:client/features/visitor_interactions/presentation/event_checkin_sheet.dart';
import 'package:client/features/visitor_interactions/presentation/quiz_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

class _A11yPublicContentRepo extends Fake implements PublicContentRepository {
  static final DateTime _now = DateTime.utc(2026, 12, 6, 16, 0);

  @override
  Future<CachedResult<CourseInfo>> getCourseInfo() async => CachedResult(
        data: const CourseInfo(
          id: 'course-1',
          slug: 'dsm-fatec-zs',
          title: 'Desenvolvimento de Software Multiplataforma',
          summary: 'Formação prática em Web, Mobile, Nuvem e Inteligência Artificial.',
          graduateProfile: 'Profissional apto a projetar sistemas multiplataforma.',
          durationSemesters: 6,
          shifts: ['Matutino', 'Noturno'],
          admissionForms: ['Vestibular Fatec', 'Provão Paulista'],
        ),
        isFromCache: false,
        cachedAt: _now,
      );

  @override
  Future<CachedResult<PaginatedResult<CurriculumSubject>>> listCurriculum({
    int? semester,
    int limit = 100,
    int offset = 0,
  }) async =>
      CachedResult(
        data: const PaginatedResult(
          items: [
            CurriculumSubject(
              id: 'sub-1',
              code: 'DSM101',
              name: 'Algoritmos e Lógica de Programação',
              semester: 1,
              workloadHours: 80,
              description: 'Fundamentos de algoritmos e lógica.',
            ),
          ],
          total: 1,
          limit: 100,
          offset: 0,
        ),
        isFromCache: false,
        cachedAt: _now,
      );

  @override
  Future<CachedResult<PaginatedResult<ProjectItem>>> listProjects({
    String? technology,
    int limit = 20,
    int offset = 0,
  }) async =>
      CachedResult(
        data: const PaginatedResult(
          items: [
            ProjectItem(
              id: 'proj-1',
              title: 'DSM Conecta',
              summary: 'Plataforma institucional multiplataforma.',
              description: 'Aplicativo Flutter, Gateway FastAPI e telemetria IoT.',
              technologies: ['Flutter', 'FastAPI'],
              semesterLabel: '4º Semestre',
              authors: ['Equipe DSM'],
              repositoryUrl: 'https://github.com/CaioMtho/dsm-conecta',
            ),
          ],
          total: 1,
          limit: 20,
          offset: 0,
        ),
        isFromCache: false,
        cachedAt: _now,
      );

  @override
  Future<CachedResult<ProjectItem>> getProjectDetail(String id) async =>
      CachedResult(
        data: const ProjectItem(
          id: 'proj-1',
          title: 'DSM Conecta',
          summary: 'Plataforma institucional multiplataforma.',
          description: 'Aplicativo Flutter, Gateway FastAPI e telemetria IoT.',
          technologies: ['Flutter', 'FastAPI'],
          semesterLabel: '4º Semestre',
          authors: ['Equipe DSM'],
          repositoryUrl: 'https://github.com/CaioMtho/dsm-conecta',
        ),
        isFromCache: false,
        cachedAt: _now,
      );

  @override
  Future<CachedResult<PaginatedResult<TestimonialItem>>> listTestimonials({
    String? authorRole,
    int limit = 20,
    int offset = 0,
  }) async =>
      CachedResult(
        data: const PaginatedResult(
          items: [
            TestimonialItem(
              id: 't-1',
              authorName: 'Ana Silva',
              authorRole: 'egresso',
              graduationYear: 2025,
              quote: 'O curso DSM abriu portas no mercado de tecnologia.',
            ),
          ],
          total: 1,
          limit: 20,
          offset: 0,
        ),
        isFromCache: false,
        cachedAt: _now,
      );

  @override
  Future<CachedResult<PaginatedResult<EventItem>>> listEvents({
    bool upcoming = false,
    String? eventType,
    int limit = 20,
    int offset = 0,
  }) async =>
      CachedResult(
        data: PaginatedResult(
          items: [
            EventItem(
              id: 'ev-1',
              title: 'Feira Tecnológica DSM',
              description: 'Exposição aberta de projetos acadêmicos.',
              eventType: 'feira',
              locationName: 'FATEC Zona Sul',
              latitude: -23.66,
              longitude: -46.72,
              startsAt: DateTime.utc(2026, 12, 20, 14, 0),
              endsAt: DateTime.utc(2026, 12, 20, 18, 0),
            ),
          ],
          total: 1,
          limit: 20,
          offset: 0,
        ),
        isFromCache: false,
        cachedAt: _now,
      );

  @override
  Future<CachedResult<EventItem>> getEventDetail(String id) async =>
      CachedResult(
        data: EventItem(
          id: 'ev-1',
          title: 'Feira Tecnológica DSM',
          description: 'Exposição aberta de projetos acadêmicos.',
          eventType: 'feira',
          locationName: 'FATEC Zona Sul',
          latitude: -23.66,
          longitude: -46.72,
          startsAt: DateTime.utc(2026, 12, 20, 14, 0),
          endsAt: DateTime.utc(2026, 12, 20, 18, 0),
        ),
        isFromCache: false,
        cachedAt: _now,
      );

  @override
  Future<CachedResult<PaginatedResult<FaqItem>>> listFaqs({
    int limit = 100,
    int offset = 0,
  }) async =>
      CachedResult(
        data: const PaginatedResult(
          items: [
            FaqItem(
              id: 'faq-1',
              question: 'O curso DSM é gratuito?',
              answer: 'Sim, 100% gratuito na FATEC.',
              displayOrder: 1,
            ),
          ],
          total: 1,
          limit: 100,
          offset: 0,
        ),
        isFromCache: false,
        cachedAt: _now,
      );
}

class _A11yVisitorInteractionsRepo extends Fake
    implements VisitorInteractionsRepository {
  static final DateTime _now = DateTime.utc(2026, 12, 6, 16, 0);

  @override
  Future<CachedResult<List<QuizQuestion>>> getQuizQuestions() async =>
      CachedResult(
        data: const [
          QuizQuestion(
            id: 'q-1',
            prompt: 'Qual área de desenvolvimento você mais aprecia?',
            displayOrder: 1,
            options: [
              QuizOption(id: 'o-1', label: 'Aplicativos Flutter e Web', displayOrder: 1),
              QuizOption(id: 'o-2', label: 'APIs e bancos de dados', displayOrder: 2),
            ],
          ),
        ],
        isFromCache: false,
        cachedAt: _now,
      );

  @override
  Future<SessionHistory> getSessionHistory(
    String sessionId, {
    int limit = 50,
  }) async =>
      SessionHistory(
        sessionId: sessionId,
        telemetryEvents: const [],
        eventCheckins: const [],
        quizSubmissions: const [],
      );
}

class _A11yAuthRepo implements AuthRepository {
  @override
  Future<AuthTokenResponse> login({
    required String email,
    required String password,
  }) async =>
      const AuthTokenResponse(
        accessToken: 'jwt-a11y',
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

  @override
  Future<AdminUser> me() async => (await login(email: '', password: '')).user;
}

class _A11yMetricsRepo implements MetricsRepository {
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
  }) async =>
      HistoricalMetricsResponse(
        granularity: granularity,
        from: DateTime.utc(2026, 12, 5),
        to: DateTime.utc(2026, 12, 6),
        items: const [],
      );

  @override
  Future<RealtimeSnapshot> fetchRealtimeSnapshot(MetricsWindow window) async =>
      RealtimeSnapshot(
        window: window.apiValue,
        generatedAt: DateTime.utc(2026, 12, 6, 18),
        activeVisitors: 12,
        totalEvents: 150,
        standVisitorCount: 30,
        eventCheckins: const {'feira': 10},
        topContents: const [
          TopContentItem(screenName: '/projetos', accessCount: 42),
        ],
        quizDistribution: const {
          'fullstack': QuizProfileMetric(count: 8, percentage: 100.0),
        },
        anomalyStatus: const AnomalyStatus(
          bucketSizeSeconds: 10,
          currentCount: 2,
          movingAverage: 2.0,
          stdDev: 1.0,
          zScore: 0.0,
          threshold: 2.0,
          isAnomaly: false,
        ),
        recentAlerts: const [],
      );
}

class _NoopWsSink implements WebSocketSink {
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
  WebSocketSink get sink => _NoopWsSink();

  Future<void> dispose() => _controller.close();
}

void main() {
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  final screens = <String, Widget Function()>{
    'CourseHomeScreen': () => const Scaffold(body: CourseHomeScreen()),
    'CurriculumScreen': () => const Scaffold(body: CurriculumScreen()),
    'ProjectsScreen': () => const Scaffold(body: ProjectsScreen()),
    'ProjectDetailScreen': () =>
        const Scaffold(body: ProjectDetailScreen(projectId: 'proj-1')),
    'TestimonialsScreen': () => const Scaffold(body: TestimonialsScreen()),
    'EventsScreen': () => const Scaffold(body: EventsScreen()),
    'EventDetailScreen': () =>
        const Scaffold(body: EventDetailScreen(eventId: 'ev-1')),
    'ContactFaqScreen': () => const Scaffold(body: ContactFaqScreen()),
    'QuizScreen': () => const Scaffold(body: QuizScreen()),
    'EventCheckinSheet': () => const Scaffold(
          body: EventCheckinSheet(
            eventId: 'ev-1',
            eventTitle: 'Feira Tecnológica DSM',
          ),
        ),
    'SettingsScreen': () => const SettingsScreen(),
    'ConsentDialog': () => const Scaffold(body: ConsentDialog()),
    'AdminLoginScreen': () => const AdminLoginScreen(),
    'AdminDashboardScreen': () => const AdminDashboardScreen(),
    'AppShell': () => AppShell(
          title: 'DSM Conecta',
          currentLocation: '/',
          onNavigate: (_) {},
          onOpenPrivacy: () {},
          onOpenAdmin: () {},
          child: const CourseHomeScreen(),
        ),
  };

  List<Override> buildOverrides(
    _NoopWsChannel wsChannel, {
    SharedPreferences? customPrefs,
  }) {
    final tokenStorage = InMemoryTokenStorage();
    return [
      sharedPreferencesProvider.overrideWithValue(customPrefs ?? prefs),
      publicContentRepositoryProvider.overrideWithValue(_A11yPublicContentRepo()),
      visitorInteractionsRepositoryProvider
          .overrideWithValue(_A11yVisitorInteractionsRepo()),
      qrCameraScannerOpenerProvider.overrideWithValue(null),
      mqttConnectionStatusProvider
          .overrideWith((ref) => Stream.value(MqttConnectionStatus.connected)),
      tokenStorageProvider.overrideWithValue(tokenStorage),
      authRepositoryProvider.overrideWithValue(_A11yAuthRepo()),
      metricsRepositoryProvider.overrideWithValue(_A11yMetricsRepo()),
      metricsWsClientFactoryProvider.overrideWithValue(
        ({required void Function(String?) onAuthFailure}) => MetricsWsClient(
          config: const ApiConfig(apiBaseUrl: 'http://localhost:80'),
          channelFactory: (_) => wsChannel,
          onAuthFailure: onAuthFailure,
        ),
      ),
    ];
  }

  group('Accessibility Audit (RNF19)', () {
    for (final entry in screens.entries) {
      testWidgets(
        '${entry.key} meets contrast, tap target and labeled tap target guidelines in Light and Dark themes',
        (tester) async {
          tester.view.physicalSize = const Size(800, 1400);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.reset);

          SharedPreferences.setMockInitialValues({
            'privacy_consent_status': 'accepted',
            'privacy_telemetry_accepted': true,
            'privacy_sensors_accepted': false,
            'anonymous_session_id': '550e8400-e29b-41d4-a716-446655440000',
          });
          final activePrefs = await SharedPreferences.getInstance();

          for (final theme in [AppTheme.light(), AppTheme.dark()]) {
            final wsChannel = _NoopWsChannel();
            addTearDown(wsChannel.dispose);
            final handle = tester.ensureSemantics();
            try {
              await tester.pumpWidget(
                ProviderScope(
                  key: ValueKey(theme.brightness),
                  overrides: buildOverrides(wsChannel, customPrefs: activePrefs),
                  child: MaterialApp(
                    theme: theme,
                    home: entry.value(),
                  ),
                ),
              );
              await tester.pumpAndSettle();

              await expectLater(
                tester,
                meetsGuideline(textContrastGuideline),
              );
              await expectLater(
                tester,
                meetsGuideline(androidTapTargetGuideline),
              );
              await expectLater(
                tester,
                meetsGuideline(labeledTapTargetGuideline),
              );
            } finally {
              handle.dispose();
            }
          }
        },
      );

      testWidgets(
        '${entry.key} renders without overflow at 360px width with TextScaler 2.0',
        (tester) async {
          tester.view.physicalSize = const Size(360, 800);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.reset);

          final wsChannel = _NoopWsChannel();
          addTearDown(wsChannel.dispose);

          await tester.pumpWidget(
            ProviderScope(
              overrides: buildOverrides(wsChannel),
              child: MaterialApp(
                theme: AppTheme.light(),
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    textScaler: const TextScaler.linear(2.0),
                  ),
                  child: child!,
                ),
                home: entry.value(),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets(
      'AppShell meets accessibility guidelines across mobile, tablet and desktop breakpoints',
      (tester) async {
        for (final size in const [
          Size(360, 800),
          Size(800, 900),
          Size(1280, 900),
        ]) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.reset);

          final wsChannel = _NoopWsChannel();
          addTearDown(wsChannel.dispose);
          final handle = tester.ensureSemantics();
          try {
            await tester.pumpWidget(
              ProviderScope(
                overrides: buildOverrides(wsChannel),
                child: MaterialApp(
                  theme: AppTheme.light(),
                  home: AppShell(
                    title: 'DSM Conecta',
                    currentLocation: '/',
                    onNavigate: (_) {},
                    onOpenPrivacy: () {},
                    onOpenAdmin: () {},
                    child: const CourseHomeScreen(),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();

            await expectLater(tester, meetsGuideline(textContrastGuideline));
            await expectLater(
              tester,
              meetsGuideline(androidTapTargetGuideline),
            );
            await expectLater(
              tester,
              meetsGuideline(labeledTapTargetGuideline),
            );
          } finally {
            handle.dispose();
          }
        }
      },
    );
  });
}
