import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/cache/offline_mode_banner.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/navigation/app_routes.dart';
import '../data/public_content_models.dart';
import 'public_content_providers.dart';
import 'widgets/public_content_states.dart';

class _ShortcutItem {
  final String title;
  final String subtitle;
  final IconData icon;
  final String route;

  const _ShortcutItem({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.route,
  });
}

const List<_ShortcutItem> _homeShortcuts = [
  _ShortcutItem(
    title: 'Matriz Curricular',
    subtitle: 'Disciplinas e carga horária dos 6 semestres.',
    icon: Icons.menu_book_outlined,
    route: AppRoutes.curriculum,
  ),
  _ShortcutItem(
    title: 'Projetos',
    subtitle: 'Vitrine de soluções desenvolvidas pelos estudantes.',
    icon: Icons.code_outlined,
    route: AppRoutes.projects,
  ),
  _ShortcutItem(
    title: 'Depoimentos',
    subtitle: 'Relatos de estudantes e egressos do curso DSM.',
    icon: Icons.forum_outlined,
    route: AppRoutes.testimonials,
  ),
  _ShortcutItem(
    title: 'Eventos',
    subtitle: 'Vestibular, feiras tecnológicas e palestras.',
    icon: Icons.event_outlined,
    route: AppRoutes.events,
  ),
  _ShortcutItem(
    title: 'Dúvidas e FAQ',
    subtitle: 'Perguntas frequentes e contato com a coordenação.',
    icon: Icons.help_outline,
    route: AppRoutes.contact,
  ),
  _ShortcutItem(
    title: 'Quiz Vocacional',
    subtitle: 'Descubra seu perfil em desenvolvimento multiplataforma.',
    icon: Icons.quiz_outlined,
    route: AppRoutes.quiz,
  ),
];

class CourseHomeScreen extends ConsumerWidget {
  const CourseHomeScreen({super.key});

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(courseInfoProvider);
    try {
      await ref.read(courseInfoProvider.future);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncCourse = ref.watch(courseInfoProvider);

    return asyncCourse.when(
      skipLoadingOnRefresh: asyncCourse.hasValue,
      loading: () => const PublicLoadingView(
        message: 'Carregando informações do curso DSM...',
      ),
      error: (error, _) => PublicErrorView(
        error: error,
        onRetry: () => ref.invalidate(courseInfoProvider),
      ),
      data: (result) {
        final course = result.data;
        final theme = Theme.of(context);
        final colorScheme = theme.colorScheme;
        final customColors = context.customColors;

        return PublicPageFrame(
          onRefresh: () => _refresh(ref),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (result.isFromCache) ...[
                OfflineModeBanner(
                  cachedAt: result.cachedAt,
                  isRefreshing: asyncCourse.isRefreshing,
                  onRefresh: () => unawaited(_refresh(ref)),
                ),
                const SizedBox(height: AppSpacing.md),
              ],
              _CourseHeroCard(
                course: course,
                onShare: () {
                  unawaited(
                    sharePublicContent(
                      ref: ref,
                      context: context,
                      contentType: 'course',
                      contentId: course.slug,
                      subject: course.title,
                      text:
                          'Conheça o curso ${course.title} na FATEC Zona Sul! ${course.summary}',
                    ),
                  );
                },
              ),
              const SizedBox(height: AppSpacing.lg),
              LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth >= 760;
                  final profileCard = DsCard.institutional(
                    title: 'Perfil do Egresso',
                    leading: const Icon(Icons.workspace_premium_outlined),
                    body: Text(
                      course.graduateProfile,
                      style: theme.textTheme.bodyMedium,
                    ),
                  );
                  final detailsCard = DsCard.institutional(
                    title: 'Turnos e Formas de Ingresso',
                    leading: const Icon(Icons.schedule_outlined),
                    body: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Turnos disponíveis',
                          style: theme.textTheme.titleSmall,
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Wrap(
                          spacing: AppSpacing.xs,
                          runSpacing: AppSpacing.xs,
                          children: [
                            for (final shift in course.shifts)
                              DsBadge(
                                label: shift,
                                tone: DsBadgeTone.primary,
                              ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.md),
                        Text(
                          'Formas de ingresso',
                          style: theme.textTheme.titleSmall,
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        for (final form in course.admissionForms)
                          Padding(
                            padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.check_circle_outline,
                                  size: 18,
                                  color: customColors.success,
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                Expanded(
                                  child: Text(
                                    form,
                                    style: theme.textTheme.bodyMedium,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  );

                  if (wide) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: profileCard),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(child: detailsCard),
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      profileCard,
                      const SizedBox(height: AppSpacing.md),
                      detailsCard,
                    ],
                  );
                },
              ),
              const SizedBox(height: AppSpacing.xl),
              Text(
                'Explore o DSM Conecta',
                style: theme.textTheme.titleLarge?.copyWith(
                  color: colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              LayoutBuilder(
                builder: (context, constraints) {
                  final columns = constraints.maxWidth >= 900
                      ? 3
                      : constraints.maxWidth >= 580
                          ? 2
                          : 1;
                  final itemWidth =
                      (constraints.maxWidth - (columns - 1) * AppSpacing.md) /
                          columns;
                  return Wrap(
                    spacing: AppSpacing.md,
                    runSpacing: AppSpacing.md,
                    children: [
                      for (final item in _homeShortcuts)
                        SizedBox(
                          width: itemWidth,
                          child: DsCard.institutional(
                            title: item.title,
                            leading: Icon(item.icon),
                            body: Text(
                              item.subtitle,
                              style: theme.textTheme.bodyMedium,
                            ),
                            onTap: () => context.go(item.route),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }
}

class _CourseHeroCard extends StatelessWidget {
  final CourseInfo course;
  final VoidCallback onShare;

  const _CourseHeroCard({
    required this.course,
    required this.onShare,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final customColors = context.customColors;

    return DsCard(
      accentColor: customColors.brandAccent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              const DsBadge(
                label: 'FATEC Zona Sul • CPS',
                tone: DsBadgeTone.primary,
                icon: Icons.school_outlined,
              ),
              DsBadge(
                label: '${course.durationSemesters} semestres',
                tone: DsBadgeTone.info,
                icon: Icons.calendar_today_outlined,
              ),
              const DsBadge(
                label: '100% Gratuito',
                tone: DsBadgeTone.success,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            course.title,
            style: theme.textTheme.headlineSmall,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            course.summary,
            style: theme.textTheme.bodyLarge,
          ),
          const SizedBox(height: AppSpacing.lg),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              DsButton(
                label: 'Ver matriz curricular',
                icon: Icons.menu_book_outlined,
                onPressed: () => context.go(AppRoutes.curriculum),
              ),
              DsButton(
                label: 'Compartilhar curso',
                icon: Icons.share_outlined,
                variant: DsButtonVariant.outlined,
                onPressed: onShare,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
