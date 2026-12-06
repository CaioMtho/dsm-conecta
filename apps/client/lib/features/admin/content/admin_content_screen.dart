import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design_system/design_system.dart';
import '../../../core/navigation/app_routes.dart';
import '../auth/auth_notifier.dart';
import '../shared/admin_scaffold.dart';
import 'admin_content_forms.dart';
import 'admin_content_models.dart';
import 'admin_content_notifier.dart';
import 'event_qr_modal.dart';

class AdminContentScreen extends ConsumerStatefulWidget {
  const AdminContentScreen({super.key});

  @override
  ConsumerState<AdminContentScreen> createState() => _AdminContentScreenState();
}

class _AdminContentScreenState extends ConsumerState<AdminContentScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(adminContentNotifierProvider.notifier).load();
      }
    });
  }

  Future<void> _openCreateDialog(
    AdminContentResource resource,
    bool isCoordinator,
  ) async {
    await showAdminContentFormDialog(
      context: context,
      resource: resource,
      isCoordinator: isCoordinator,
      onSubmit: (item) =>
          ref.read(adminContentNotifierProvider.notifier).createItem(item),
    );
  }

  Future<void> _openEditDialog(
    AdminContentResource resource,
    bool isCoordinator,
    Object item,
    String id,
  ) async {
    await showAdminContentFormDialog(
      context: context,
      resource: resource,
      isCoordinator: isCoordinator,
      initialItem: item,
      onSubmit: (updated) => ref
          .read(adminContentNotifierProvider.notifier)
          .updateItem(id, updated),
    );
  }

  Future<void> _confirmAndDelete(String id, String title) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        key: const Key('delete_confirm_dialog'),
        title: const Text('Excluir item'),
        content: Text(
          'Tem certeza de que deseja excluir "$title"? '
          'Esta ação não pode ser desfeita.',
        ),
        actions: [
          DsButton(
            key: const Key('delete_cancel_button'),
            label: 'Cancelar',
            variant: DsButtonVariant.text,
            onPressed: () => Navigator.of(dialogContext).pop(false),
          ),
          DsButton(
            key: const Key('delete_confirm_button'),
            label: 'Excluir',
            variant: DsButtonVariant.primary,
            isDestructive: true,
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await ref.read(adminContentNotifierProvider.notifier).deleteItem(id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authNotifierProvider);
    final isCoordinator = authState.isCoordinator;
    final state = ref.watch(adminContentNotifierProvider);
    final notifier = ref.read(adminContentNotifierProvider.notifier);

    ref.listen<AdminContentState>(adminContentNotifierProvider, (prev, next) {
      final feedback = next.feedbackMessage;
      if (feedback != null && feedback != prev?.feedbackMessage && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(feedback)),
        );
      }
    });

    return AdminScaffold(
      currentRoute: AppRoutes.adminContent,
      title: 'Gestão de Conteúdo',
      actions: [
        IconButton(
          key: const Key('admin_content_refresh_button'),
          tooltip: 'Atualizar',
          icon: const Icon(Icons.refresh),
          onPressed: state.isLoading ? null : () => notifier.load(),
        ),
      ],
      body: ListView(
        padding: AppSpacing.pagePadding,
        children: [
          _buildResourceSelector(context, state, notifier),
          const SizedBox(height: AppSpacing.md),
          _buildHeaderAndActions(context, state, isCoordinator),
          const SizedBox(height: AppSpacing.md),
          _buildStatusFilters(context, state, notifier),
          if (state.errorMessage != null) ...[
            const SizedBox(height: AppSpacing.md),
            _buildErrorBanner(context, state.errorMessage!, notifier),
          ],
          const SizedBox(height: AppSpacing.md),
          if (state.isLoading && state.items.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpacing.xl),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (state.items.isEmpty)
            _buildEmptyState(context, state)
          else ...[
            for (final item in state.items) ...[
              _buildContentCard(context, state, item, isCoordinator, notifier),
              const SizedBox(height: AppSpacing.md),
            ],
            _buildPaginationControls(context, state, notifier),
          ],
        ],
      ),
    );
  }

  Widget _buildResourceSelector(
    BuildContext context,
    AdminContentState state,
    AdminContentNotifier notifier,
  ) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Módulo de conteúdo',
          style: theme.textTheme.labelLarge,
        ),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            for (final resource in AdminContentResource.values)
              DsChip(
                key: Key('resource_chip_${resource.name}'),
                label: resource.shortLabel,
                selected: state.selectedResource == resource,
                onSelected: (_) => notifier.selectResource(resource),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildHeaderAndActions(
    BuildContext context,
    AdminContentState state,
    bool isCoordinator,
  ) {
    final theme = Theme.of(context);
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSpacing.md,
      runSpacing: AppSpacing.sm,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            Text(
              state.selectedResource.label,
              style: theme.textTheme.titleLarge,
            ),
            if (isCoordinator)
              DsBadge(
                key: const Key('pending_approval_badge'),
                label: '${state.pendingCount} pendente(s) de aprovação',
                tone: state.pendingCount > 0
                    ? DsBadgeTone.warning
                    : DsBadgeTone.neutral,
                icon: Icons.pending_actions_outlined,
              ),
          ],
        ),
        DsButton(
          key: const Key('new_content_button'),
          label: 'Novo item',
          icon: Icons.add,
          variant: DsButtonVariant.primary,
          size: DsButtonSize.small,
          onPressed: state.isSubmitting
              ? null
              : () => _openCreateDialog(
                    state.selectedResource,
                    isCoordinator,
                  ),
        ),
      ],
    );
  }

  Widget _buildStatusFilters(
    BuildContext context,
    AdminContentState state,
    AdminContentNotifier notifier,
  ) {
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        DsChip(
          key: const Key('status_filter_all'),
          label: 'Todos',
          selected: state.statusFilter == null,
          onSelected: (_) => notifier.selectStatusFilter(null),
        ),
        for (final status in ContentStatus.values)
          DsChip(
            key: Key('status_filter_${status.apiValue}'),
            label: status.label,
            selected: state.statusFilter == status,
            onSelected: (_) => notifier.selectStatusFilter(status),
          ),
      ],
    );
  }

  Widget _buildErrorBanner(
    BuildContext context,
    String message,
    AdminContentNotifier notifier,
  ) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: colorScheme.errorContainer,
        borderRadius: AppRadius.borderMd,
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        children: [
          Text(
            message,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colorScheme.onErrorContainer,
            ),
          ),
          DsButton(
            label: 'Tentar novamente',
            variant: DsButtonVariant.outlined,
            size: DsButtonSize.small,
            isDestructive: true,
            onPressed: () => notifier.load(),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context, AdminContentState state) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return DsCard(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
        child: Column(
          children: [
            Icon(
              Icons.inbox_outlined,
              size: 40,
              color: colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Nenhum item encontrado para os filtros selecionados.',
              style: theme.textTheme.bodyLarge,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContentCard(
    BuildContext context,
    AdminContentState state,
    Object item,
    bool isCoordinator,
    AdminContentNotifier notifier,
  ) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final viewData = _extractViewData(item);

    return DsCard(
      key: Key('content_card_${viewData.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                viewData.title,
                style: theme.textTheme.titleMedium,
              ),
              DsBadge(
                label: viewData.status.label,
                tone: viewData.status.badgeTone,
              ),
            ],
          ),
          if (viewData.subtitle != null && viewData.subtitle!.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              viewData.subtitle!,
              style: theme.textTheme.labelMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          Text(
            viewData.summary,
            style: theme.textTheme.bodyMedium,
          ),
          if (item is AdminEvent && item.qrToken.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              'QR Token: ${item.qrToken}',
              style: theme.textTheme.labelMedium?.copyWith(
                color: colorScheme.primary,
              ),
            ),
          ],
          if (viewData.status == ContentStatus.publicado &&
              (viewData.audit.approvedBy != null ||
                  viewData.audit.approvedAt != null)) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              _formatApprovalMetadata(viewData.audit),
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              if (item is AdminEvent)
                DsButton(
                  key: Key('event_qr_button_${item.id}'),
                  label: 'QR Code / Projeção',
                  icon: Icons.qr_code_2,
                  variant: DsButtonVariant.outlined,
                  size: DsButtonSize.small,
                  onPressed: () => showEventQrModal(context, item),
                ),
              DsButton(
                key: Key('edit_content_button_${viewData.id}'),
                label: 'Editar',
                icon: Icons.edit_outlined,
                variant: DsButtonVariant.outlined,
                size: DsButtonSize.small,
                onPressed: state.isSubmitting
                    ? null
                    : () => _openEditDialog(
                          state.selectedResource,
                          isCoordinator,
                          item,
                          viewData.id,
                        ),
              ),
              if (!isCoordinator &&
                  viewData.status == ContentStatus.rascunho)
                DsButton(
                  key: Key('submit_approval_button_${viewData.id}'),
                  label: 'Submeter para aprovação',
                  icon: Icons.send_outlined,
                  variant: DsButtonVariant.secondary,
                  size: DsButtonSize.small,
                  onPressed: state.isSubmitting
                      ? null
                      : () => notifier.updateStatus(
                            viewData.id,
                            ContentStatus.pendenteAprovacao,
                          ),
                ),
              if (isCoordinator) ...[
                if (viewData.status != ContentStatus.publicado)
                  DsButton(
                    key: Key('approve_publish_button_${viewData.id}'),
                    label: 'Aprovar e Publicar',
                    icon: Icons.check_circle_outline,
                    variant: DsButtonVariant.primary,
                    size: DsButtonSize.small,
                    onPressed: state.isSubmitting
                        ? null
                        : () => notifier.updateStatus(
                              viewData.id,
                              ContentStatus.publicado,
                            ),
                  ),
                if (viewData.status != ContentStatus.arquivado)
                  DsButton(
                    key: Key('archive_content_button_${viewData.id}'),
                    label: 'Arquivar',
                    icon: Icons.archive_outlined,
                    variant: DsButtonVariant.secondary,
                    size: DsButtonSize.small,
                    onPressed: state.isSubmitting
                        ? null
                        : () => notifier.updateStatus(
                              viewData.id,
                              ContentStatus.arquivado,
                            ),
                  ),
                DsButton(
                  key: Key('delete_content_button_${viewData.id}'),
                  label: 'Excluir',
                  icon: Icons.delete_outline,
                  variant: DsButtonVariant.outlined,
                  size: DsButtonSize.small,
                  isDestructive: true,
                  onPressed: state.isSubmitting
                      ? null
                      : () => _confirmAndDelete(viewData.id, viewData.title),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPaginationControls(
    BuildContext context,
    AdminContentState state,
    AdminContentNotifier notifier,
  ) {
    final theme = Theme.of(context);
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSpacing.md,
      runSpacing: AppSpacing.sm,
      children: [
        Text(
          'Total: ${state.total} • Página ${state.currentPage} de ${state.totalPages}',
          style: theme.textTheme.bodySmall,
        ),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            DsButton(
              key: const Key('pagination_previous_button'),
              label: 'Anterior',
              icon: Icons.chevron_left,
              variant: DsButtonVariant.outlined,
              size: DsButtonSize.small,
              onPressed: state.hasPrevious && !state.isLoading
                  ? () => notifier.previousPage()
                  : null,
            ),
            DsButton(
              key: const Key('pagination_next_button'),
              label: 'Próxima',
              icon: Icons.chevron_right,
              variant: DsButtonVariant.outlined,
              size: DsButtonSize.small,
              onPressed: state.hasNext && !state.isLoading
                  ? () => notifier.nextPage()
                  : null,
            ),
          ],
        ),
      ],
    );
  }

  _ContentViewData _extractViewData(Object item) {
    return switch (item) {
      final AdminCourseInfo c => _ContentViewData(
          id: c.id,
          status: c.status,
          audit: c.audit,
          title: c.title,
          subtitle: '${c.slug} • ${c.durationSemesters} semestres',
          summary: c.summary,
        ),
      final AdminCurriculumSubject s => _ContentViewData(
          id: s.id,
          status: s.status,
          audit: s.audit,
          title: '${s.code} — ${s.name}',
          subtitle: '${s.semester}º semestre • ${s.workloadHours}h',
          summary: s.description,
        ),
      final AdminProject p => _ContentViewData(
          id: p.id,
          status: p.status,
          audit: p.audit,
          title: p.title,
          subtitle: p.semesterLabel,
          summary: p.summary,
        ),
      final AdminTestimonial t => _ContentViewData(
          id: t.id,
          status: t.status,
          audit: t.audit,
          title: t.authorName,
          subtitle: t.graduationYear != null
              ? '${t.authorRole.label} (${t.graduationYear})'
              : t.authorRole.label,
          summary: t.quote,
        ),
      final AdminEvent e => _ContentViewData(
          id: e.id,
          status: e.status,
          audit: e.audit,
          title: e.title,
          subtitle: '${e.eventType.label} • ${e.locationName}',
          summary: e.description,
        ),
      final AdminFaq f => _ContentViewData(
          id: f.id,
          status: f.status,
          audit: f.audit,
          title: f.question,
          subtitle: 'Ordem: ${f.displayOrder}',
          summary: f.answer,
        ),
      final AdminQuizQuestion q => _ContentViewData(
          id: q.id,
          status: q.status,
          audit: q.audit,
          title: q.prompt,
          subtitle:
              'Ordem: ${q.displayOrder} • ${q.options.length} alternativa(s)',
          summary: q.options.map((o) => o.label).join(' | '),
        ),
      _ => throw ArgumentError('Tipo de item desconhecido: $item'),
    };
  }

  String _formatApprovalMetadata(AdminAuditFields audit) {
    final approver = audit.approvedBy ?? 'coordenação';
    final approvedAt = audit.approvedAt;
    if (approvedAt == null) {
      return 'Aprovado por $approver';
    }
    final local = approvedAt.toLocal();
    final dd = local.day.toString().padLeft(2, '0');
    final mm = local.month.toString().padLeft(2, '0');
    final yyyy = local.year.toString();
    final hh = local.hour.toString().padLeft(2, '0');
    final min = local.minute.toString().padLeft(2, '0');
    return 'Aprovado por $approver em $dd/$mm/$yyyy $hh:$min';
  }
}

class _ContentViewData {
  final String id;
  final ContentStatus status;
  final AdminAuditFields audit;
  final String title;
  final String? subtitle;
  final String summary;

  const _ContentViewData({
    required this.id,
    required this.status,
    required this.audit,
    required this.title,
    this.subtitle,
    required this.summary,
  });
}
