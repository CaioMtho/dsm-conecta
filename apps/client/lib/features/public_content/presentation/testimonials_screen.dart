import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/cache/offline_mode_banner.dart';
import '../../../core/design_system/design_system.dart';
import '../data/public_content_models.dart';
import 'public_content_providers.dart';
import 'widgets/public_content_states.dart';

class TestimonialsScreen extends ConsumerStatefulWidget {
  const TestimonialsScreen({super.key});

  @override
  ConsumerState<TestimonialsScreen> createState() => _TestimonialsScreenState();
}

class _TestimonialsScreenState extends ConsumerState<TestimonialsScreen> {
  String? _selectedRole;

  Future<void> _refresh() async {
    ref.invalidate(testimonialsProvider(_selectedRole));
    await ref.read(testimonialsProvider(_selectedRole).future);
  }

  String _roleLabel(String role) {
    return switch (role) {
      'estudante' => 'Estudante',
      'egresso' => 'Egresso',
      _ => role,
    };
  }

  @override
  Widget build(BuildContext context) {
    final asyncTestimonials = ref.watch(testimonialsProvider(_selectedRole));
    final theme = Theme.of(context);

    return PublicPageFrame(
      onRefresh: _refresh,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Depoimentos',
            style: theme.textTheme.headlineSmall,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Relatos reais de estudantes e egressos sobre a experiência no curso DSM.',
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              DsChip(
                label: 'Todos',
                selected: _selectedRole == null,
                onSelected: (_) => setState(() => _selectedRole = null),
              ),
              DsChip(
                label: 'Estudantes',
                selected: _selectedRole == 'estudante',
                onSelected: (_) =>
                    setState(() => _selectedRole = 'estudante'),
              ),
              DsChip(
                label: 'Egressos',
                selected: _selectedRole == 'egresso',
                onSelected: (_) => setState(() => _selectedRole = 'egresso'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          asyncTestimonials.when(
            loading: () => const PublicLoadingView(
              message: 'Carregando depoimentos...',
            ),
            error: (error, _) => PublicErrorView(
              error: error,
              onRetry: () => ref.invalidate(testimonialsProvider(_selectedRole)),
            ),
            data: (result) {
              final items = result.data.items;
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
                  if (items.isEmpty)
                    PublicEmptyView(
                      title: 'Nenhum depoimento encontrado',
                      message: _selectedRole == null
                          ? 'Ainda não há depoimentos publicados.'
                          : 'Não há depoimentos publicados para este perfil.',
                      icon: Icons.forum_outlined,
                      action: _selectedRole != null
                          ? DsButton(
                              label: 'Ver todos',
                              variant: DsButtonVariant.outlined,
                              onPressed: () =>
                                  setState(() => _selectedRole = null),
                            )
                          : null,
                    )
                  else
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final columns = constraints.maxWidth >= 760 ? 2 : 1;
                        final itemWidth = (constraints.maxWidth -
                                (columns - 1) * AppSpacing.md) /
                            columns;
                        return Wrap(
                          spacing: AppSpacing.md,
                          runSpacing: AppSpacing.md,
                          children: [
                            for (final item in items)
                              SizedBox(
                                width: itemWidth,
                                child: _TestimonialCard(
                                  item: item,
                                  roleLabel: _roleLabel(item.authorRole),
                                  onShare: () {
                                    unawaited(
                                      sharePublicContent(
                                        ref: ref,
                                        context: context,
                                        contentType: 'testimonial',
                                        contentId: item.id,
                                        subject:
                                            'Depoimento de ${item.authorName} • DSM FATEC',
                                        text:
                                            '"${item.quote}" — ${item.authorName} (${_roleLabel(item.authorRole)}, DSM FATEC Zona Sul)',
                                      ),
                                    );
                                  },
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

class _TestimonialCard extends StatelessWidget {
  final TestimonialItem item;
  final String roleLabel;
  final VoidCallback onShare;

  const _TestimonialCard({
    required this.item,
    required this.roleLabel,
    required this.onShare,
  });

  String _initials(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'DS';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts.first.substring(0, 1) + parts.last.substring(0, 1))
        .toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final Widget avatar = item.photoUrl != null
        ? ClipOval(
            child: PublicNetworkImage(
              imageUrl: item.photoUrl,
              semanticLabel: 'Foto de ${item.authorName}',
              width: 48,
              height: 48,
              fallbackIcon: Icons.person_outline,
            ),
          )
        : CircleAvatar(
            radius: 24,
            backgroundColor: colorScheme.primaryContainer,
            foregroundColor: colorScheme.onPrimaryContainer,
            child: Text(
              _initials(item.authorName),
              style: theme.textTheme.titleSmall?.copyWith(
                color: colorScheme.onPrimaryContainer,
              ),
            ),
          );

    return DsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              avatar,
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.authorName,
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xs,
                      children: [
                        DsBadge(
                          label: roleLabel,
                          tone: item.authorRole == 'egresso'
                              ? DsBadgeTone.success
                              : DsBadgeTone.primary,
                        ),
                        if (item.graduationYear != null)
                          DsBadge(
                            label: 'Turma ${item.graduationYear}',
                            tone: DsBadgeTone.neutral,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            '"${item.quote}"',
            style: theme.textTheme.bodyLarge,
          ),
          const SizedBox(height: AppSpacing.md),
          Align(
            alignment: Alignment.centerRight,
            child: DsButton(
              label: 'Compartilhar',
              icon: Icons.share_outlined,
              variant: DsButtonVariant.text,
              size: DsButtonSize.small,
              onPressed: onShare,
            ),
          ),
        ],
      ),
    );
  }
}
