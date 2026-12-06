import 'package:client/core/cache/cached_result.dart';
import 'package:client/core/cache/offline_mode_banner.dart';
import 'package:client/core/design_system/design_system.dart';
import 'package:client/core/network/api/api_exceptions.dart';
import 'package:client/core/share/share_service.dart';
import 'package:client/features/public_content/data/public_content_models.dart';
import 'package:client/features/public_content/data/public_content_repository.dart';
import 'package:client/features/public_content/presentation/course_home_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

class _FakeCourseRepository extends Fake implements PublicContentRepository {
  Future<CachedResult<CourseInfo>> Function() onGetCourse;

  _FakeCourseRepository(this.onGetCourse);

  @override
  Future<CachedResult<CourseInfo>> getCourseInfo() => onGetCourse();
}

CourseInfo _sampleCourse() {
  return const CourseInfo(
    id: 'course-1',
    slug: 'dsm-fatec-zs',
    title: 'Desenvolvimento de Software Multiplataforma',
    summary: 'Formação prática em Web, Mobile, Nuvem e Inteligência Artificial.',
    graduateProfile: 'Profissional capaz de projetar e entregar software multiplataforma.',
    durationSemesters: 6,
    shifts: ['Matutino', 'Noturno'],
    admissionForms: ['Vestibular Fatec', 'Provão Paulista'],
  );
}

Widget _buildRouterHarness({
  required PublicContentRepository repository,
  ShareService? shareService,
  void Function(String path)? onNavigated,
}) {
  final router = GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => const Scaffold(body: CourseHomeScreen()),
      ),
      GoRoute(
        path: '/matriz',
        builder: (context, state) {
          onNavigated?.call('/matriz');
          return const Scaffold(body: Text('Rota Matriz'));
        },
      ),
      GoRoute(
        path: '/projetos',
        builder: (context, state) => const Scaffold(body: Text('Rota Projetos')),
      ),
      GoRoute(
        path: '/depoimentos',
        builder: (context, state) => const Scaffold(body: Text('Rota Depoimentos')),
      ),
      GoRoute(
        path: '/eventos',
        builder: (context, state) => const Scaffold(body: Text('Rota Eventos')),
      ),
      GoRoute(
        path: '/duvidas',
        builder: (context, state) => const Scaffold(body: Text('Rota Dúvidas')),
      ),
      GoRoute(
        path: '/quiz',
        builder: (context, state) => const Scaffold(body: Text('Rota Quiz')),
      ),
    ],
  );

  return ProviderScope(
    overrides: [
      publicContentRepositoryProvider.overrideWithValue(repository),
      if (shareService != null) shareServiceProvider.overrideWithValue(shareService),
    ],
    child: MaterialApp.router(
      theme: AppTheme.light(),
      routerConfig: router,
    ),
  );
}

void main() {
  group('CourseHomeScreen (RF01)', () {
    testWidgets('renders course info, offline banner when cached, share action and shortcuts', (tester) async {
      String? sharedText;
      final shareService = ShareService(
        nativeShare: ({required text, subject}) async {
          sharedText = text;
        },
      );
      final repo = _FakeCourseRepository(
        () async => CachedResult<CourseInfo>(
          data: _sampleCourse(),
          isFromCache: true,
          cachedAt: DateTime.utc(2026, 12, 6, 15, 0),
        ),
      );

      String? navigated;
      await tester.pumpWidget(
        _buildRouterHarness(
          repository: repo,
          shareService: shareService,
          onNavigated: (path) => navigated = path,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(OfflineModeBanner), findsOneWidget);
      expect(find.text('Desenvolvimento de Software Multiplataforma'), findsOneWidget);
      expect(find.text('6 semestres'), findsOneWidget);
      expect(find.text('Matutino'), findsOneWidget);
      expect(find.text('Vestibular Fatec'), findsOneWidget);

      await tester.tap(find.text('Compartilhar curso'));
      await tester.pumpAndSettle();
      expect(sharedText, contains('Desenvolvimento de Software Multiplataforma'));

      await tester.ensureVisible(find.text('Matriz Curricular'));
      await tester.tap(find.text('Matriz Curricular'));
      await tester.pumpAndSettle();
      expect(navigated, '/matriz');
      expect(find.text('Rota Matriz'), findsOneWidget);
    });

    testWidgets('renders error state and retries successfully', (tester) async {
      var attempts = 0;
      final repo = _FakeCourseRepository(() async {
        attempts++;
        if (attempts == 1) {
          throw const NetworkOfflineException();
        }
        return CachedResult<CourseInfo>(
          data: _sampleCourse(),
          isFromCache: false,
          cachedAt: DateTime.utc(2026, 12, 6, 15, 0),
        );
      });

      await tester.pumpWidget(_buildRouterHarness(repository: repo));
      await tester.pumpAndSettle();

      expect(find.text('Tentar novamente'), findsOneWidget);
      await tester.tap(find.text('Tentar novamente'));
      await tester.pumpAndSettle();

      expect(find.text('Desenvolvimento de Software Multiplataforma'), findsOneWidget);
      expect(find.byType(OfflineModeBanner), findsNothing);
    });

    testWidgets('handles OfflineModeBanner refresh failure without unhandled async exceptions', (tester) async {
      var attempts = 0;
      final repo = _FakeCourseRepository(() async {
        attempts++;
        if (attempts == 1) {
          return CachedResult<CourseInfo>(
            data: _sampleCourse(),
            isFromCache: true,
            cachedAt: DateTime.utc(2026, 12, 6, 15, 0),
          );
        }
        throw const ServerException(statusCode: 503, message: 'Indisponível');
      });

      await tester.pumpWidget(_buildRouterHarness(repository: repo));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('offline_banner_refresh_button')));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Indisponível'), findsOneWidget);
    });
  });
}
