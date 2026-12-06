import 'dart:async';

import 'package:client/core/cache/cached_result.dart';
import 'package:client/core/design_system/design_system.dart';
import 'package:client/core/navigation/app_router.dart';
import 'package:client/core/navigation/app_routes.dart';
import 'package:client/core/navigation/telemetry_route_observer.dart';
import 'package:client/core/network/api/api_config.dart';
import 'package:client/core/network/mqtt/mqtt_connection_status.dart';
import 'package:client/core/network/mqtt/mqtt_service.dart';
import 'package:client/core/privacy/privacy_storage.dart';
import 'package:client/core/telemetry/telemetry_dispatcher.dart';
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
import 'package:client/features/public_metrics/public_metrics_models.dart';
import 'package:client/features/public_metrics/public_metrics_notifier.dart';
import 'package:client/features/public_metrics/public_metrics_repository.dart';
import 'package:client/features/public_metrics/public_metrics_screen.dart';
import 'package:client/features/public_metrics/public_metrics_ws_client.dart';
import 'package:client/features/settings/settings_screen.dart';
import 'package:client/features/visitor_interactions/data/visitor_interaction_models.dart';
import 'package:client/features/visitor_interactions/data/visitor_interactions_repository.dart';
import 'package:client/features/visitor_interactions/presentation/quiz_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RecordingTelemetryDispatcher extends Fake implements TelemetryDispatcher {
  final List<String> trackedScreens = [];

  @override
  Future<bool> dispatchScreenInteraction({
    required String screenName,
    required double durationSeconds,
  }) async {
    trackedScreens.add(screenName);
    return true;
  }
}

class _StubPublicContentRepository extends Fake
    implements PublicContentRepository {
  static final DateTime _now = DateTime.utc(2026, 12, 6, 16, 0);

  @override
  Future<CachedResult<CourseInfo>> getCourseInfo() async {
    return CachedResult(
      data: const CourseInfo(
        id: 'course-1',
        slug: 'dsm',
        title: 'Desenvolvimento de Software Multiplataforma',
        summary: 'Curso superior em tecnologia.',
        graduateProfile: 'Desenvolvedor multiplataforma.',
        durationSemesters: 6,
        shifts: ['Noturno'],
        admissionForms: ['Vestibular Fatec'],
      ),
      isFromCache: false,
      cachedAt: _now,
    );
  }

  @override
  Future<CachedResult<PaginatedResult<CurriculumSubject>>> listCurriculum({
    int? semester,
    int limit = 100,
    int offset = 0,
  }) async {
    return CachedResult(
      data: const PaginatedResult(items: [], total: 0, limit: 100, offset: 0),
      isFromCache: false,
      cachedAt: _now,
    );
  }

  @override
  Future<CachedResult<PaginatedResult<ProjectItem>>> listProjects({
    String? technology,
    int limit = 20,
    int offset = 0,
  }) async {
    return CachedResult(
      data: const PaginatedResult(items: [], total: 0, limit: 20, offset: 0),
      isFromCache: false,
      cachedAt: _now,
    );
  }

  @override
  Future<CachedResult<ProjectItem>> getProjectDetail(String id) async {
    return CachedResult(
      data: ProjectItem(
        id: id,
        title: 'Projeto #$id',
        summary: 'Resumo do projeto $id',
        description: 'Descrição do projeto $id',
        technologies: const ['Flutter'],
        authors: const ['Equipe DSM'],
      ),
      isFromCache: false,
      cachedAt: _now,
    );
  }

  @override
  Future<CachedResult<PaginatedResult<TestimonialItem>>> listTestimonials({
    String? authorRole,
    int limit = 20,
    int offset = 0,
  }) async {
    return CachedResult(
      data: const PaginatedResult(items: [], total: 0, limit: 20, offset: 0),
      isFromCache: false,
      cachedAt: _now,
    );
  }

  @override
  Future<CachedResult<PaginatedResult<EventItem>>> listEvents({
    bool upcoming = false,
    String? eventType,
    int limit = 20,
    int offset = 0,
  }) async {
    return CachedResult(
      data: const PaginatedResult(items: [], total: 0, limit: 20, offset: 0),
      isFromCache: false,
      cachedAt: _now,
    );
  }

  @override
  Future<CachedResult<EventItem>> getEventDetail(String id) async {
    return CachedResult(
      data: EventItem(
        id: id,
        title: 'Evento #$id',
        description: 'Descrição do evento $id',
        eventType: 'vestibular',
        locationName: 'FATEC Zona Sul',
        startsAt: _now,
      ),
      isFromCache: false,
      cachedAt: _now,
    );
  }

  @override
  Future<CachedResult<PaginatedResult<FaqItem>>> listFaqs({
    int limit = 50,
    int offset = 0,
  }) async {
    return CachedResult(
      data: const PaginatedResult(items: [], total: 0, limit: 50, offset: 0),
      isFromCache: false,
      cachedAt: _now,
    );
  }
}

class _StubVisitorInteractionsRepository extends Fake
    implements VisitorInteractionsRepository {
  static final DateTime _now = DateTime.utc(2026, 12, 6, 16, 0);

  @override
  Future<CachedResult<List<QuizQuestion>>> getQuizQuestions() async {
    return CachedResult(
      data: const [],
      isFromCache: false,
      cachedAt: _now,
    );
  }
}

class _StubPublicMetricsRepository extends Fake
    implements PublicMetricsRepository {
  static final DateTime _now = DateTime.utc(2026, 12, 6, 16, 0);

  @override
  Future<PublicMetricsResponse> fetchPublicMetrics({
    required MetricsGranularity granularity,
    DateTime? from,
    DateTime? to,
  }) async {
    return PublicMetricsResponse(
      granularity: granularity,
      from: _now.subtract(const Duration(days: 7)),
      to: _now,
      privacyPolicy: const PrivacyPolicyMetadata(),
      items: const [],
    );
  }
}

void main() {
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  group('AppRouter', () {
    testWidgets('resolves all public, detail and admin named routes with single Navigator', (
      tester,
    ) async {
      final dispatcher = _RecordingTelemetryDispatcher();
      final observer = TelemetryRouteObserver(dispatcher: dispatcher);
      final router = createAppRouter(observer: observer);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            publicContentRepositoryProvider.overrideWithValue(
              _StubPublicContentRepository(),
            ),
            visitorInteractionsRepositoryProvider.overrideWithValue(
              _StubVisitorInteractionsRepository(),
            ),
            publicMetricsRepositoryProvider.overrideWithValue(
              _StubPublicMetricsRepository(),
            ),
            publicMetricsWsClientFactoryProvider.overrideWithValue(
              () => PublicMetricsWsClient(
                config: const ApiConfig(apiBaseUrl: 'http://localhost:80'),
                channelFactory: (_) => throw StateError('offline'),
                timerFactory: (_, _) => Timer(const Duration(hours: 1), () {}),
              ),
            ),
            mqttConnectionStatusProvider.overrideWith(
              (ref) => Stream.value(MqttConnectionStatus.connected),
            ),
          ],
          child: MaterialApp.router(
            theme: AppTheme.light(),
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(Navigator), findsOneWidget);
      expect(find.byType(CourseHomeScreen), findsOneWidget);

      router.go(AppRoutes.curriculum);
      await tester.pumpAndSettle();
      expect(find.byType(CurriculumScreen), findsOneWidget);

      router.go(AppRoutes.projects);
      await tester.pumpAndSettle();
      expect(find.byType(ProjectsScreen), findsOneWidget);

      router.go('/projetos/42');
      await tester.pumpAndSettle();
      expect(find.byType(ProjectDetailScreen), findsOneWidget);
      expect(find.text('Projeto #42'), findsOneWidget);

      router.go(AppRoutes.testimonials);
      await tester.pumpAndSettle();
      expect(find.byType(TestimonialsScreen), findsOneWidget);

      router.go(AppRoutes.events);
      await tester.pumpAndSettle();
      expect(find.byType(EventsScreen), findsOneWidget);

      router.go('/eventos/ev-99');
      await tester.pumpAndSettle();
      expect(find.byType(EventDetailScreen), findsOneWidget);
      expect(find.text('Evento #ev-99'), findsOneWidget);

      router.go(AppRoutes.contact);
      await tester.pumpAndSettle();
      expect(find.byType(ContactFaqScreen), findsOneWidget);

      router.go(AppRoutes.quiz);
      await tester.pumpAndSettle();
      expect(find.byType(QuizScreen), findsOneWidget);

      router.go(AppRoutes.publicMetrics);
      await tester.pumpAndSettle();
      expect(find.byType(PublicMetricsScreen), findsOneWidget);

      router.go(AppRoutes.adminDashboard);
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(DsAppBar),
          matching: find.text('Dashboard Analítico'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('tracks SettingsScreen route via TelemetryRouteObserver on push and pop', (
      tester,
    ) async {
      final dispatcher = _RecordingTelemetryDispatcher();
      final observer = TelemetryRouteObserver(dispatcher: dispatcher);
      final router = createAppRouter(observer: observer);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            publicContentRepositoryProvider.overrideWithValue(
              _StubPublicContentRepository(),
            ),
            visitorInteractionsRepositoryProvider.overrideWithValue(
              _StubVisitorInteractionsRepository(),
            ),
            publicMetricsRepositoryProvider.overrideWithValue(
              _StubPublicMetricsRepository(),
            ),
            publicMetricsWsClientFactoryProvider.overrideWithValue(
              () => PublicMetricsWsClient(
                config: const ApiConfig(apiBaseUrl: 'http://localhost:80'),
                channelFactory: (_) => throw StateError('offline'),
                timerFactory: (_, _) => Timer(const Duration(hours: 1), () {}),
              ),
            ),
            mqttConnectionStatusProvider.overrideWith(
              (ref) => Stream.value(MqttConnectionStatus.connected),
            ),
          ],
          child: MaterialApp.router(
            theme: AppTheme.light(),
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('appbar_settings_button')));
      await tester.pumpAndSettle();
      expect(find.byType(SettingsScreen), findsOneWidget);

      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      navigator.pop();
      await tester.pumpAndSettle();

      expect(dispatcher.trackedScreens, contains('SettingsScreen'));
    });
  });
}
