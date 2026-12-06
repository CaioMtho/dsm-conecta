import 'package:client/core/cache/cached_result.dart';
import 'package:client/core/cache/offline_mode_banner.dart';
import 'package:client/core/design_system/design_system.dart';
import 'package:client/core/share/share_service.dart';
import 'package:client/features/public_content/data/public_content_models.dart';
import 'package:client/features/public_content/data/public_content_repository.dart';
import 'package:client/features/public_content/presentation/project_detail_screen.dart';
import 'package:client/features/public_content/presentation/projects_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

class _FakeProjectsRepository extends Fake implements PublicContentRepository {
  final List<String?> requestedTechnologies = [];
  bool isFromCache = false;
  final List<ProjectItem> projects = const [
    ProjectItem(
      id: 'proj-1',
      title: 'DSM Conecta',
      summary: 'Plataforma institucional multiplataforma.',
      description: 'Aplicativo completo em Flutter, FastAPI, PostgreSQL e MQTT.',
      imageUrl: 'http://invalid.example.test/proj1.png',
      technologies: ['Flutter', 'FastAPI'],
      semesterLabel: '4º Semestre',
      authors: ['Ana Silva', 'Bruno Costa'],
      repositoryUrl: 'https://github.com/CaioMtho/dsm-conecta',
    ),
    ProjectItem(
      id: 'proj-2',
      title: 'AgroSense IoT',
      summary: 'Monitoramento inteligente de estufas.',
      description: 'Sensores ESP32 integrados a painel analítico.',
      imageUrl: null,
      technologies: ['Python', 'MQTT'],
      semesterLabel: '5º Semestre',
      authors: ['Carla Dias'],
      repositoryUrl: null,
    ),
  ];

  @override
  Future<CachedResult<PaginatedResult<ProjectItem>>> listProjects({
    String? technology,
    int limit = 20,
    int offset = 0,
  }) async {
    requestedTechnologies.add(technology);
    final filtered = technology == null
        ? projects
        : projects
            .where((p) => p.technologies.contains(technology))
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
  Future<CachedResult<ProjectItem>> getProjectDetail(String id) async {
    final match = projects.firstWhere((p) => p.id == id);
    return CachedResult(
      data: match,
      isFromCache: isFromCache,
      cachedAt: DateTime.utc(2026, 12, 6, 15, 0),
    );
  }
}

void main() {
  group('ProjectsScreen and ProjectDetailScreen (RF03)', () {
    testWidgets('filters by technology, handles invalid image fallback, and navigates to detail with share', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final repo = _FakeProjectsRepository()..isFromCache = true;
      String? sharedText;
      final shareService = ShareService(
        nativeShare: ({required text, subject}) async {
          sharedText = text;
        },
      );

      final router = GoRouter(
        initialLocation: '/projetos',
        routes: [
          GoRoute(
            path: '/projetos',
            builder: (context, state) => const Scaffold(body: ProjectsScreen()),
          ),
          GoRoute(
            path: '/projetos/:id',
            builder: (context, state) => Scaffold(
              body: ProjectDetailScreen(
                projectId: state.pathParameters['id']!,
              ),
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
      expect(find.text('DSM Conecta'), findsOneWidget);
      expect(find.text('AgroSense IoT'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilterChip, 'Flutter'));
      await tester.pumpAndSettle();
      expect(repo.requestedTechnologies, contains('Flutter'));
      expect(find.text('DSM Conecta'), findsOneWidget);
      expect(find.text('AgroSense IoT'), findsNothing);

      await tester.tap(find.text('DSM Conecta'));
      await tester.pumpAndSettle();

      expect(
        find.text('Aplicativo completo em Flutter, FastAPI, PostgreSQL e MQTT.'),
        findsOneWidget,
      );
      expect(find.text('Ana Silva'), findsOneWidget);
      expect(
        find.text('https://github.com/CaioMtho/dsm-conecta'),
        findsOneWidget,
      );

      await tester.tap(find.text('Compartilhar projeto'));
      await tester.pumpAndSettle();
      expect(sharedText, contains('DSM Conecta'));
    });

    testWidgets('deduplicates technology chips case-insensitively and loads next page via Carregar mais', (tester) async {
      final repo = _PaginatedProjectsRepository();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            publicContentRepositoryProvider.overrideWithValue(repo),
          ],
          child: MaterialApp(
            theme: AppTheme.dark(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(2.0),
              ),
              child: child!,
            ),
            home: const Scaffold(body: ProjectsScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.widgetWithText(FilterChip, 'Flutter'), findsOneWidget);
      expect(find.widgetWithText(FilterChip, 'flutter'), findsNothing);
      expect(find.text('Projeto Página 1'), findsOneWidget);
      expect(find.text('Projeto Página 2'), findsNothing);

      final loadMore = find.text('Carregar mais');
      expect(loadMore, findsOneWidget);
      await tester.ensureVisible(loadMore);
      await tester.tap(loadMore);
      await tester.pumpAndSettle();

      expect(find.text('Projeto Página 2'), findsOneWidget);
      expect(find.text('Carregar mais'), findsNothing);
    });
  });
}

class _PaginatedProjectsRepository extends Fake
    implements PublicContentRepository {
  @override
  Future<CachedResult<PaginatedResult<ProjectItem>>> listProjects({
    String? technology,
    int limit = 20,
    int offset = 0,
  }) async {
    final pageItems = offset == 0
        ? const [
            ProjectItem(
              id: 'p1',
              title: 'Projeto Página 1',
              summary: 'Primeiro projeto.',
              description: 'Detalhes 1.',
              technologies: ['Flutter'],
              authors: ['Alice'],
            ),
            ProjectItem(
              id: 'p1b',
              title: 'Projeto Casing',
              summary: 'Segundo projeto.',
              description: 'Detalhes 1b.',
              technologies: ['flutter'],
              authors: ['Bob'],
            ),
          ]
        : const [
            ProjectItem(
              id: 'p2',
              title: 'Projeto Página 2',
              summary: 'Projeto da segunda página.',
              description: 'Detalhes 2.',
              technologies: ['FastAPI'],
              authors: ['Carol'],
            ),
          ];

    return CachedResult(
      data: PaginatedResult(
        items: pageItems,
        total: 3,
        limit: limit,
        offset: offset,
      ),
      isFromCache: false,
      cachedAt: DateTime.utc(2026, 12, 6, 16, 0),
    );
  }
}
