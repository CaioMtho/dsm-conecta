import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/cache/offline_mode_banner.dart';
import '../../../core/design_system/design_system.dart';
import '../data/public_content_models.dart';
import 'public_content_providers.dart';
import 'widgets/public_content_states.dart';

class CurriculumScreen extends ConsumerStatefulWidget {
  const CurriculumScreen({super.key});

  @override
  ConsumerState<CurriculumScreen> createState() => _CurriculumScreenState();
}

class _CurriculumScreenState extends ConsumerState<CurriculumScreen> {
  int? _selectedSemester;
  final Set<String> _expandedSubjectIds = {};

  Future<void> _refresh() async {
    ref.invalidate(curriculumProvider(_selectedSemester));
    try {
      await ref.read(curriculumProvider(_selectedSemester).future);
    } catch (_) {}
  }

  void _toggleSubject(String id) {
    setState(() {
      if (!_expandedSubjectIds.remove(id)) {
        _expandedSubjectIds.add(id);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final asyncCurriculum = ref.watch(curriculumProvider(_selectedSemester));
    final theme = Theme.of(context);

    return PublicPageFrame(
      onRefresh: _refresh,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Matriz Curricular DSM',
            style: theme.textTheme.headlineSmall,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Selecione um semestre ou toque em uma disciplina para consultar a ementa completa.',
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              DsChip(
                label: 'Todos',
                selected: _selectedSemester == null,
                onSelected: (_) => setState(() => _selectedSemester = null),
              ),
              for (var semester = 1; semester <= 6; semester++)
                DsChip(
                  label: '$semesterº Sem',
                  selected: _selectedSemester == semester,
                  onSelected: (_) =>
                      setState(() => _selectedSemester = semester),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          asyncCurriculum.when(
            skipLoadingOnRefresh: asyncCurriculum.hasValue,
            loading: () => const PublicLoadingView(
              message: 'Carregando disciplinas da matriz curricular...',
            ),
            error: (error, _) => PublicErrorView(
              error: error,
              onRetry: () =>
                  ref.invalidate(curriculumProvider(_selectedSemester)),
            ),
            data: (result) {
              final items = result.data.items;
              final totalHours = items.fold<int>(
                0,
                (acc, item) => acc + item.workloadHours,
              );

              final grouped = <int, List<CurriculumSubject>>{};
              for (final subject in items) {
                grouped.putIfAbsent(subject.semester, () => []).add(subject);
              }
              final semesters = grouped.keys.toList()..sort();

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (result.isFromCache) ...[
                    OfflineModeBanner(
                      cachedAt: result.cachedAt,
                      isRefreshing: asyncCurriculum.isRefreshing,
                      onRefresh: () => unawaited(_refresh()),
                    ),
                    const SizedBox(height: AppSpacing.md),
                  ],
                  if (items.isEmpty)
                    PublicEmptyView(
                      title: 'Nenhuma disciplina encontrada',
                      message: _selectedSemester == null
                          ? 'Ainda não há disciplinas cadastradas para a matriz curricular.'
                          : 'Não há disciplinas cadastradas para o $_selectedSemesterº semestre.',
                      icon: Icons.menu_book_outlined,
                      action: _selectedSemester != null
                          ? DsButton(
                              label: 'Ver todos os semestres',
                              variant: DsButtonVariant.outlined,
                              onPressed: () =>
                                  setState(() => _selectedSemester = null),
                            )
                          : null,
                    )
                  else ...[
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.xs,
                      children: [
                        DsBadge(
                          label: '${items.length} disciplina(s)',
                          tone: DsBadgeTone.primary,
                        ),
                        DsBadge(
                          label: 'Carga horária: ${totalHours}h',
                          tone: DsBadgeTone.info,
                          icon: Icons.schedule_outlined,
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    for (final semester in semesters) ...[
                      Padding(
                        padding: const EdgeInsets.only(
                          top: AppSpacing.sm,
                          bottom: AppSpacing.sm,
                        ),
                        child: Text(
                          '$semesterº Semestre',
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                      for (final subject in grouped[semester]!) ...[
                        DsCard.subject(
                          code: subject.code,
                          title: subject.name,
                          semesterLabel: '${subject.semester}º Semestre',
                          workloadLabel: '${subject.workloadHours}h',
                          description: _expandedSubjectIds.contains(subject.id)
                              ? subject.description
                              : null,
                          onTap: () => _toggleSubject(subject.id),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                      ],
                    ],
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
