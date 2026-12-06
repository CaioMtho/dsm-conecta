import 'package:client/core/cache/cached_result.dart';
import 'package:client/core/cache/offline_mode_banner.dart';
import 'package:client/core/design_system/design_system.dart';
import 'package:client/core/share/share_service.dart';
import 'package:client/features/public_content/data/public_content_models.dart';
import 'package:client/features/public_content/data/public_content_repository.dart';
import 'package:client/features/public_content/presentation/event_detail_screen.dart';
import 'package:client/features/public_content/presentation/events_screen.dart';
import 'package:client/features/public_content/presentation/testimonials_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

class _FakeCommunityRepository extends Fake implements PublicContentRepository {
  final List<String?> requestedRoles = [];
  final List<({bool upcoming, String? eventType})> requestedEventQueries = [];
  bool isFromCache = false;

  final List<TestimonialItem> testimonials = const [
    TestimonialItem(
      id: 't1',
      authorName: 'Ana Silva',
      authorRole: 'egresso',
      graduationYear: 2025,
      quote: 'O curso DSM transformou minha carreira em engenharia de software.',
      photoUrl: null,
    ),
    TestimonialItem(
      id: 't2',
      authorName: 'Lucas Souza',
      authorRole: 'estudante',
      graduationYear: null,
      quote: 'Os projetos integradores desde o primeiro semestre fazem toda diferença.',
      photoUrl: null,
    ),
  ];

  final List<EventItem> events = [
    EventItem(
      id: 'ev-1',
      title: 'Vestibular FATEC 2027',
      description: 'Inscrições e orientações para ingresso no curso DSM.',
      eventType: 'vestibular',
      locationName: 'FATEC Zona Sul - Auditório',
      latitude: -23.66,
      longitude: -46.72,
      startsAt: DateTime.utc(2026, 12, 15, 14, 0),
      endsAt: DateTime.utc(2026, 12, 15, 18, 0),
    ),
    EventItem(
      id: 'ev-2',
      title: 'Feira Tecnológica DSM',
      description: 'Apresentação de projetos interdisciplinares aberta ao público.',
      eventType: 'feira',
      locationName: 'FATEC Zona Sul - Pátio Central',
      latitude: null,
      longitude: null,
      startsAt: DateTime.utc(2026, 12, 20, 10, 0),
      endsAt: DateTime.utc(2026, 12, 20, 16, 0),
    ),
  ];

  @override
  Future<CachedResult<PaginatedResult<TestimonialItem>>> listTestimonials({
    String? authorRole,
    int limit = 20,
    int offset = 0,
  }) async {
    requestedRoles.add(authorRole);
    final filtered = authorRole == null
        ? testimonials
        : testimonials
            .where((t) => t.authorRole == authorRole)
            .toList(growable: false);
    return CachedResult(
      data: PaginatedResult(
        items: filtered,
        total: filtered.length,
        limit: limit,
        offset: offset,
      ),
      isFromCache: isFromCache,
      cachedAt: DateTime.utc(2026, 12, 6, 15, 0),
    );
  }

  @override
  Future<CachedResult<PaginatedResult<EventItem>>> listEvents({
    bool upcoming = false,
    String? eventType,
    int limit = 20,
    int offset = 0,
  }) async {
    requestedEventQueries.add((upcoming: upcoming, eventType: eventType));
    final filtered = eventType == null
        ? events
        : events
            .where((e) => e.eventType == eventType)
            .toList(growable: false);
    return CachedResult(
      data: PaginatedResult(
        items: filtered,
        total: filtered.length,
        limit: limit,
        offset: offset,
      ),
      isFromCache: isFromCache,
      cachedAt: DateTime.utc(2026, 12, 6, 15, 0),
    );
  }

  @override
  Future<CachedResult<EventItem>> getEventDetail(String id) async {
    final match = events.firstWhere((e) => e.id == id);
    return CachedResult(
      data: match,
      isFromCache: isFromCache,
      cachedAt: DateTime.utc(2026, 12, 6, 15, 0),
    );
  }
}

void main() {
  group('TestimonialsScreen (RF04)', () {
    testWidgets('filters by author role, shows offline banner and shares quote', (tester) async {
      final repo = _FakeCommunityRepository()..isFromCache = true;
      String? sharedText;
      final shareService = ShareService(
        nativeShare: ({required text, subject}) async {
          sharedText = text;
        },
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            publicContentRepositoryProvider.overrideWithValue(repo),
            shareServiceProvider.overrideWithValue(shareService),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const Scaffold(body: TestimonialsScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(OfflineModeBanner), findsOneWidget);
      expect(find.text('Ana Silva'), findsOneWidget);
      expect(find.text('Lucas Souza'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilterChip, 'Estudantes'));
      await tester.pumpAndSettle();
      expect(repo.requestedRoles, contains('estudante'));
      expect(find.text('Lucas Souza'), findsOneWidget);
      expect(find.text('Ana Silva'), findsNothing);

      await tester.tap(find.text('Compartilhar'));
      await tester.pumpAndSettle();
      expect(sharedText, contains('Lucas Souza'));
    });
  });

  group('EventsScreen and EventDetailScreen (RF05)', () {
    testWidgets('toggles upcoming/type filters, opens event detail with check-in CTA and share', (tester) async {
      final repo = _FakeCommunityRepository()..isFromCache = true;
      String? sharedText;
      final shareService = ShareService(
        nativeShare: ({required text, subject}) async {
          sharedText = text;
        },
      );

      final router = GoRouter(
        initialLocation: '/eventos',
        routes: [
          GoRoute(
            path: '/eventos',
            builder: (context, state) => const Scaffold(body: EventsScreen()),
          ),
          GoRoute(
            path: '/eventos/:id',
            builder: (context, state) => Scaffold(
              body: EventDetailScreen(eventId: state.pathParameters['id']!),
            ),
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            publicContentRepositoryProvider.overrideWithValue(repo),
            shareServiceProvider.overrideWithValue(shareService),
          ],
          child: MaterialApp.router(
            theme: AppTheme.light(),
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(OfflineModeBanner), findsOneWidget);
      expect(find.text('Vestibular FATEC 2027'), findsOneWidget);
      expect(find.text('Feira Tecnológica DSM'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilterChip, 'Somente futuros'));
      await tester.pumpAndSettle();
      expect(
        repo.requestedEventQueries.any((q) => q.upcoming == true),
        isTrue,
      );

      await tester.tap(find.widgetWithText(FilterChip, 'Vestibular'));
      await tester.pumpAndSettle();
      expect(find.text('Vestibular FATEC 2027'), findsOneWidget);
      expect(find.text('Feira Tecnológica DSM'), findsNothing);

      await tester.tap(find.text('Vestibular FATEC 2027'));
      await tester.pumpAndSettle();

      expect(
        find.text('Inscrições e orientações para ingresso no curso DSM.'),
        findsOneWidget,
      );
      expect(find.text('FATEC Zona Sul - Auditório'), findsOneWidget);
      expect(find.text('Registrar Presença (Check-in)'), findsOneWidget);

      await tester.tap(find.text('Registrar Presença (Check-in)'));
      await tester.pumpAndSettle();
      expect(find.text('Check-in no Evento'), findsOneWidget);
      await tester.tap(find.byTooltip('Fechar'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Compartilhar evento'));
      await tester.pumpAndSettle();
      expect(sharedText, contains('Vestibular FATEC 2027'));
    });
  });
}
