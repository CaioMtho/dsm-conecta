import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/cache/offline_mode_banner.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/navigation/app_routes.dart';
import '../data/public_content_models.dart';
import '../data/public_content_repository.dart';
import 'public_content_providers.dart';
import 'widgets/public_content_states.dart';

class ProjectsScreen extends ConsumerStatefulWidget {
  const ProjectsScreen({super.key});

  @override
  ConsumerState<ProjectsScreen> createState() => _ProjectsScreenState();
}

class _ProjectsScreenState extends ConsumerState<ProjectsScreen> {
  String? _selectedTechnology;
  final Map<String, String> _knownTechnologies = {};
  final List<ProjectItem> _extraItems = [];
  bool _isLoadingMore = false;
  int? _latestTotal;

  void _selectTechnology(String? technology) {
    setState(() {
      _selectedTechnology = technology;
      _extraItems.clear();
      _latestTotal = null;
    });
  }

  Future<void> _refresh() async {
    setState(() {
      _extraItems.clear();
      _latestTotal = null;
    });
    ref.invalidate(projectsProvider(_selectedTechnology));
    try {
      await ref.read(projectsProvider(_selectedTechnology).future);
    } catch (_) {}
  }

  Future<void> _loadMore(int currentCount) async {
    if (_isLoadingMore) return;
    setState(() => _isLoadingMore = true);
    try {
      final page = await ref
          .read(publicContentRepositoryProvider)
          .listProjects(
            technology: _selectedTechnology,
            offset: currentCount,
          );
      if (!mounted) return;
      setState(() {
        _extraItems.addAll(page.data.items);
        _latestTotal = page.data.total;
        _isLoadingMore = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _isLoadingMore = false);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(friendlyPublicErrorMessage(error))),
        );
    }
  }

  List<String> _computeTechnologies(List<ProjectItem> loaded) {
    if (_selectedTechnology == null) {
      _knownTechnologies.clear();
    }
    for (final project in loaded) {
      for (final rawTech in project.technologies) {
        final trimmed = rawTech.trim();
        if (trimmed.isEmpty) continue;
        _knownTechnologies.putIfAbsent(trimmed.toLowerCase(), () => trimmed);
      }
    }
    final list = _knownTechnologies.values.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final asyncProjects = ref.watch(projectsProvider(_selectedTechnology));
    final theme = Theme.of(context);

    final firstPageItems = asyncProjects.valueOrNull?.data.items ?? const [];
    final allLoaded = [...firstPageItems, ..._extraItems];
    final technologies = _computeTechnologies(allLoaded);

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
                  onSelected: (_) => _selectTechnology(null),
                ),
                for (final tech in technologies)
                  DsChip(
                    label: tech,
                    selected: _selectedTechnology?.toLowerCase() ==
                        tech.toLowerCase(),
                    onSelected: (_) => _selectTechnology(tech),
                  ),
              ],
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          asyncProjects.when(
            skipLoadingOnRefresh: asyncProjects.hasValue,
            loading: () => const PublicLoadingView(
              message: 'Carregando projetos dos estudantes...',
            ),
            error: (error, _) => PublicErrorView(
              error: error,
              onRetry: () =>
                  ref.invalidate(projectsProvider(_selectedTechnology)),
            ),
            data: (result) {
              final projects = [...result.data.items, ..._extraItems];
              final total = _latestTotal ?? result.data.total;
              final hasMore = projects.length < total;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (result.isFromCache) ...[
                    OfflineModeBanner(
                      cachedAt: result.cachedAt,
                      isRefreshing: asyncProjects.isRefreshing,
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
                              onPressed: () => _selectTechnology(null),
                            )
                          : null,
                    )
                  else ...[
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
                    if (hasMore) ...[
                      const SizedBox(height: AppSpacing.lg),
                      Center(
                        child: DsButton(
                          label: 'Carregar mais',
                          icon: Icons.expand_more,
                          variant: DsButtonVariant.outlined,
                          isLoading: _isLoadingMore,
                          onPressed: () => unawaited(_loadMore(projects.length)),
                        ),
                      ),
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
