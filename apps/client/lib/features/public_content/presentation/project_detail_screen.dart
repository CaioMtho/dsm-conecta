import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/cache/offline_mode_banner.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/navigation/app_routes.dart';
import 'public_content_providers.dart';
import 'widgets/public_content_states.dart';

class ProjectDetailScreen extends ConsumerWidget {
  final String projectId;

  const ProjectDetailScreen({
    super.key,
    required this.projectId,
  });

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(projectDetailProvider(projectId));
    try {
      await ref.read(projectDetailProvider(projectId).future);
    } catch (_) {}
  }

  Future<void> _copyRepositoryUrl(BuildContext context, String url) async {
    await Clipboard.setData(ClipboardData(text: url));
    if (context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'Link do repositório copiado para a área de transferência!',
            ),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncDetail = ref.watch(projectDetailProvider(projectId));

    return asyncDetail.when(
      skipLoadingOnRefresh: asyncDetail.hasValue,
      loading: () => const PublicLoadingView(
        message: 'Carregando detalhes do projeto...',
      ),
      error: (error, _) => PublicErrorView(
        error: error,
        onRetry: () => ref.invalidate(projectDetailProvider(projectId)),
      ),
      data: (result) {
        final project = result.data;
        final theme = Theme.of(context);
        final colorScheme = theme.colorScheme;

        return PublicPageFrame(
          maxWidth: 880,
          onRefresh: () => _refresh(ref),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (result.isFromCache) ...[
                OfflineModeBanner(
                  cachedAt: result.cachedAt,
                  isRefreshing: asyncDetail.isRefreshing,
                  onRefresh: () => unawaited(_refresh(ref)),
                ),
                const SizedBox(height: AppSpacing.md),
              ],
              DsCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    PublicNetworkImage(
                      imageUrl: project.imageUrl,
                      semanticLabel: 'Capa do projeto ${project.title}',
                      height: 240,
                      fallbackIcon: Icons.devices_outlined,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.xs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          project.title,
                          style: theme.textTheme.headlineSmall,
                        ),
                        if (project.semesterLabel != null)
                          DsBadge(
                            label: project.semesterLabel!,
                            tone: DsBadgeTone.primary,
                          ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      project.summary,
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      project.description,
                      style: theme.textTheme.bodyLarge,
                    ),
                    if (project.technologies.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.lg),
                      Text(
                        'Tecnologias utilizadas',
                        style: theme.textTheme.titleSmall,
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Wrap(
                        spacing: AppSpacing.xs,
                        runSpacing: AppSpacing.xs,
                        children: [
                          for (final tech in project.technologies)
                            DsChip(label: tech),
                        ],
                      ),
                    ],
                    if (project.authors.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.lg),
                      Text(
                        'Equipe autora',
                        style: theme.textTheme.titleSmall,
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Wrap(
                        spacing: AppSpacing.xs,
                        runSpacing: AppSpacing.xs,
                        children: [
                          for (final author in project.authors)
                            DsBadge(
                              label: author,
                              tone: DsBadgeTone.neutral,
                              icon: Icons.person_outline,
                            ),
                        ],
                      ),
                    ],
                    if (project.repositoryUrl != null) ...[
                      const SizedBox(height: AppSpacing.lg),
                      Text(
                        'Repositório do projeto',
                        style: theme.textTheme.titleSmall,
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: SelectableText(
                            project.repositoryUrl!,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: colorScheme.primary,
                            ),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.lg),
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.sm,
                      children: [
                        DsButton(
                          label: 'Compartilhar projeto',
                          icon: Icons.share_outlined,
                          onPressed: () {
                            final repoSuffix = project.repositoryUrl != null
                                ? ' (${project.repositoryUrl})'
                                : '';
                            unawaited(
                              sharePublicContent(
                                ref: ref,
                                context: context,
                                contentType: 'project',
                                contentId: project.id,
                                subject: project.title,
                                text:
                                    'Projeto DSM FATEC Zona Sul: ${project.title} — ${project.summary}$repoSuffix',
                              ),
                            );
                          },
                        ),
                        if (project.repositoryUrl != null)
                          DsButton(
                            label: 'Copiar repositório',
                            icon: Icons.copy_outlined,
                            variant: DsButtonVariant.outlined,
                            onPressed: () => unawaited(
                              _copyRepositoryUrl(
                                context,
                                project.repositoryUrl!,
                              ),
                            ),
                          ),
                        DsButton(
                          label: 'Voltar aos projetos',
                          icon: Icons.arrow_back,
                          variant: DsButtonVariant.text,
                          onPressed: () {
                            if (context.canPop()) {
                              context.pop();
                            } else {
                              context.go(AppRoutes.projects);
                            }
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
