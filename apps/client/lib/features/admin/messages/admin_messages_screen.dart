import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design_system/design_system.dart';
import '../../../core/navigation/app_routes.dart';
import '../shared/admin_scaffold.dart';
import 'admin_messages_notifier.dart';

class AdminMessagesScreen extends ConsumerWidget {
  const AdminMessagesScreen({super.key});

  String _formatDate(DateTime dt) {
    final local = dt.toLocal();
    return '${local.day.toString().padLeft(2, '0')}/${local.month.toString().padLeft(2, '0')}/${local.year} ${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(adminMessagesNotifierProvider);
    final notifier = ref.read(adminMessagesNotifierProvider.notifier);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    ref.listen(adminMessagesNotifierProvider, (previous, next) {
      if (next.feedbackMessage != null && next.feedbackMessage != previous?.feedbackMessage) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
          SnackBar(
            content: Text(
              next.feedbackMessage!,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.onPrimary,
              ),
            ),
            backgroundColor: colorScheme.primary,
          ),
        );
      }
      if (next.errorMessage != null && next.errorMessage != previous?.errorMessage) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
          SnackBar(
            content: Text(
              next.errorMessage!,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.onError,
              ),
            ),
            backgroundColor: colorScheme.error,
          ),
        );
      }
    });

    return AdminScaffold(
      currentRoute: AppRoutes.adminMessages,
      title: 'Dúvidas de Visitantes',
      subtitle: 'Gerencie e responda às mensagens enviadas pelos visitantes',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: ContactMessageFilter.values.map((filter) {
                final isSelected = state.filter == filter;
                return DsChip(
                  label: filter.label,
                  selected: isSelected,
                  onSelected: (selected) => notifier.selectFilter(filter),
                );
              }).toList(),
            ),
          ),
          if (state.isLoading && state.items.isEmpty)
            const Expanded(
              child: Center(child: CircularProgressIndicator()),
            )
          else if (state.items.isEmpty)
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.inbox_outlined, size: 48, color: colorScheme.onSurfaceVariant),
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        'Nenhuma dúvida encontrada.',
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      DsButton(
                        label: 'Atualizar',
                        variant: DsButtonVariant.outlined,
                        onPressed: notifier.load,
                      ),
                    ],
                  ),
                ),
              ),
            )
          else
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                itemCount: state.items.length,
                separatorBuilder: (context, index) => const SizedBox(height: AppSpacing.md),
                itemBuilder: (context, index) {
                  final msg = state.items[index];
                  final isUpdating = state.updatingIds.contains(msg.id);
                  final formattedDate = _formatDate(msg.createdAt);
                  final senderText = msg.senderName != null && msg.senderEmail != null
                      ? '${msg.senderName} • ${msg.senderEmail}'
                      : (msg.senderName ?? msg.senderEmail ?? 'Visitante anônimo');

                  return DsCard(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Text(
                                  msg.subject,
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: colorScheme.onSurface,
                                  ),
                                ),
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              DsBadge(
                                label: msg.isResolved ? 'Resolvida' : 'Pendente',
                                tone: msg.isResolved ? DsBadgeTone.success : DsBadgeTone.warning,
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            senderText,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.primary,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            'Enviado em $formattedDate',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                          if (msg.isResolved && msg.resolvedAt != null) ...[
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              'Resolvida em ${_formatDate(msg.resolvedAt!)}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                          const SizedBox(height: AppSpacing.md),
                          Text(
                            msg.message,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: colorScheme.onSurface,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          Align(
                            alignment: Alignment.centerRight,
                            child: DsButton(
                              key: Key('resolve_message_${msg.id}'),
                              label: msg.isResolved ? 'Reabrir' : 'Marcar como resolvida',
                              variant: msg.isResolved ? DsButtonVariant.outlined : DsButtonVariant.primary,
                              isLoading: isUpdating,
                              onPressed: isUpdating ? null : () => notifier.toggleResolve(msg),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          if (state.total > state.limit)
            Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  DsButton(
                    label: 'Anterior',
                    variant: DsButtonVariant.outlined,
                    onPressed: state.hasPrevious && !state.isLoading ? notifier.previousPage : null,
                  ),
                  Text(
                    'Página ${(state.offset ~/ state.limit) + 1} de ${((state.total - 1) ~/ state.limit) + 1}',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurface,
                    ),
                  ),
                  DsButton(
                    label: 'Próxima',
                    variant: DsButtonVariant.outlined,
                    onPressed: state.hasNext && !state.isLoading ? notifier.nextPage : null,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
