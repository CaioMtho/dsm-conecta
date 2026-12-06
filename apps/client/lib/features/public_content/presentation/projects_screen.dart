import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/cache/offline_mode_banner.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/navigation/app_routes.dart';
import 'public_content_providers.dart';
import 'widgets/public_content_states.dart';

class ProjectsScreen extends ConsumerStatefulWidget {
  const ProjectsScreen({super.key});

  @override
  ConsumerState<ProjectsScreen> createState() => _ProjectsScreenState();
}

class _ProjectsScreenState extends ConsumerState<ProjectsScreen> {
  String? _selectedTechnology;
  final Set<String> _knownTechnologies = {};

  Future<void> _refresh() async {
    ref.invalidate(projectsProvider(_selectedTechnology));
    await ref.read(projectsProvider(_selectedTechnology).future);
  }

  @override
  Widget build(BuildContext context) {
    final asyncProjects = ref.watch(projectsProvider(_selectedTechnology));
    final theme = Theme.of(context);

    final loadedItems = asyncProjects.valueOrNull?.data.items;
    if (loadedItems != null) {
      for (final project in loadedItems) {
        _knownTechnologies.addAll(project.technologies);
      }
    }
    final technologies = _knownTechnologies.toList()..sort();

    return PublicPageFrame(
      onRefresh: _refresh,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Vitrine de Projetos',
            style: theme.textTheme.headlineSmall,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Conheça soluções desenvolvidas pelos estudantes do curso DSM ao longo dos semestres.',
            style: theme.textTheme.bodyMedium,
          ),
          if (technologies.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                DsChip(
                  label: 'Todas',
                  selected: _selectedTechnology == null,
                  onSelected: (_) =>
                      setState(() => _selectedTechnology = null),
                ),
                for (final tech in technologies)
                  DsChip(
                    label: tech,
                    selected: _selectedTechnology == tech,
                    onSelected: (_) =>
                        setState(() => _selectedTechnology = tech),
                  ),
              ],
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          asyncProjects.when(
            loading: () => const PublicLoadingView(
              message: 'Carregando projetos dos estudantes...',
            ),
            error: (error, _) => PublicErrorView(
              error: error,
              onRetry: () =>
                  ref.invalidate(projectsProvider(_selectedTechnology)),
            ),
            data: (result) {
              final projects = result.data.items;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (result.isFromCache) ...[
                    OfflineModeBanner(
                      cachedAt: result.cachedAt,
                      onRefresh: () => unawaited(_refresh()),
                    ),
                    const SizedBox(height: AppSpacing.md),
                  ],
                  if (projects.isEmpty)
                    PublicEmptyView(
                      title: 'Nenhum projeto encontrado',
                      message: _selectedTechnology == null
                          ? 'Ainda não há projetos publicados na vitrine.'
                          : 'Nenhum projeto encontrado com a tecnologia "$_selectedTechnology".',
                      icon: Icons.code_off_outlined,
                      action: _selectedTechnology != null
                          ? DsButton(
                              label: 'Limpar filtro',
                              variant: DsButtonVariant.outlined,
                              onPressed: () =>
                                  setState(() => _selectedTechnology = null),
                            )
                          : null,
                    )
                  else
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final columns = constraints.maxWidth >= 960
                            ? 3
                            : constraints.maxWidth >= 600
                                ? 2
                                : 1;
                        final itemWidth = (constraints.maxWidth -
                                (columns - 1) * AppSpacing.md) /
                            columns;

                        return Wrap(
                          spacing: AppSpacing.md,
                          runSpacing: AppSpacing.md,
                          children: [
                            for (final project in projects)
                              SizedBox(
                                width: itemWidth,
                                child: DsCard.project(
                                  title: project.title,
                                  summary: project.summary,
                                  semesterLabel: project.semesterLabel,
                                  technologies: project.technologies,
                                  media: PublicNetworkImage(
                                    imageUrl: project.imageUrl,
                                    semanticLabel:
                                        'Imagem do projeto ${project.title}',
                                    height: 160,
                                    fallbackIcon: Icons.devices_outlined,
                                  ),
                                  onTap: () => unawaited(
                                    context.push(
                                      AppRoutes.projectDetailPath(project.id),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
