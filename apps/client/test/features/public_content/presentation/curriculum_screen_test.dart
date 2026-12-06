import 'package:client/core/cache/cached_result.dart';
import 'package:client/core/cache/offline_mode_banner.dart';
import 'package:client/core/design_system/design_system.dart';
import 'package:client/features/public_content/data/public_content_models.dart';
import 'package:client/features/public_content/data/public_content_repository.dart';
import 'package:client/features/public_content/presentation/curriculum_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeCurriculumRepository extends Fake implements PublicContentRepository {
  final List<int?> requestedSemesters = [];
  bool isFromCache = false;
  List<CurriculumSubject> subjects = const [
    CurriculumSubject(
      id: 's1',
      code: 'DSM101',
      name: 'Algoritmos e Lógica de Programação',
      semester: 1,
      workloadHours: 80,
      description: 'Fundamentos de algoritmos, estruturas de controle e lógica.',
    ),
    CurriculumSubject(
      id: 's2',
      code: 'DSM201',
      name: 'Desenvolvimento Web II',
      semester: 2,
      workloadHours: 80,
      description: 'Construção de APIs REST e aplicações web modernas.',
    ),
  ];

  @override
  Future<CachedResult<PaginatedResult<CurriculumSubject>>> listCurriculum({
    int? semester,
    int limit = 100,
    int offset = 0,
  }) async {
    requestedSemesters.add(semester);
    final filtered = semester == null
        ? subjects
        : subjects.where((s) => s.semester == semester).toList(growable: false);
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
}

void main() {
  group('CurriculumScreen (RF02)', () {
    testWidgets('filters by semester and toggles subject ementa on tap', (tester) async {
      final repo = _FakeCurriculumRepository()..isFromCache = true;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            publicContentRepositoryProvider.overrideWithValue(repo),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const Scaffold(body: CurriculumScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(OfflineModeBanner), findsOneWidget);
      expect(find.text('Algoritmos e Lógica de Programação'), findsOneWidget);
      expect(find.text('Desenvolvimento Web II'), findsOneWidget);
      expect(
        find.text('Fundamentos de algoritmos, estruturas de controle e lógica.'),
        findsNothing,
      );

      await tester.tap(find.text('Algoritmos e Lógica de Programação'));
      await tester.pumpAndSettle();
      expect(
        find.text('Fundamentos de algoritmos, estruturas de controle e lógica.'),
        findsOneWidget,
      );

      await tester.tap(find.text('2º Sem'));
      await tester.pumpAndSettle();
      expect(repo.requestedSemesters, contains(2));
      expect(find.text('Desenvolvimento Web II'), findsOneWidget);
      expect(find.text('Algoritmos e Lógica de Programação'), findsNothing);

      await tester.tap(find.text('6º Sem'));
      await tester.pumpAndSettle();
      expect(find.text('Nenhuma disciplina encontrada'), findsOneWidget);
    });
  });
}
