import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/design_system/design_system.dart';
import '../../../core/navigation/app_routes.dart';
import '../auth/admin_user.dart';
import '../auth/auth_notifier.dart';
import 'dashboard_notifier.dart';
import 'metrics_models.dart';

enum _DashboardTab { realtime, historical }

class AdminDashboardScreen extends ConsumerStatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  ConsumerState<AdminDashboardScreen> createState() =>
      _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends ConsumerState<AdminDashboardScreen> {
  _DashboardTab _selectedTab = _DashboardTab.realtime;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(dashboardNotifierProvider.notifier).start();
      }
    });
  }

  Future<void> _pickDateRange(DashboardState state) async {
    final now = DateTime.now();
    final initialRange = DateTimeRange(
      start: state.fromDate?.toLocal() ?? now.subtract(const Duration(days: 7)),
      end: state.toDate?.toLocal() ?? now,
    );
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2025),
      lastDate: now.add(const Duration(days: 1)),
      initialDateRange: initialRange,
      helpText: 'Selecionar período histórico',
    );
    if (picked == null || !mounted) return;
    final fromUtc = DateTime(
      picked.start.year,
      picked.start.month,
      picked.start.day,
    ).toUtc();
    final toUtc = DateTime(
      picked.end.year,
      picked.end.month,
      picked.end.day,
      23,
      59,
      59,
    ).toUtc();
    await ref.read(dashboardNotifierProvider.notifier).loadHistorical(
          from: fromUtc,
          to: toUtc,
        );
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authNotifierProvider);
    final dashState = ref.watch(dashboardNotifierProvider);
    final dashNotifier = ref.read(dashboardNotifierProvider.notifier);

    ref.listen<DashboardState>(dashboardNotifierProvider, (previous, next) {
      if (!mounted) return;
      final messenger = ScaffoldMessenger.maybeOf(context);
      if (messenger == null) return;

      if (next.exportFeedback != null &&
          next.exportFeedback != previous?.exportFeedback) {
        messenger.showSnackBar(SnackBar(content: Text(next.exportFeedback!)));
        dashNotifier.clearExportMessages();
      } else if (next.exportError != null &&
          next.exportError != previous?.exportError) {
        messenger.showSnackBar(SnackBar(content: Text(next.exportError!)));
        dashNotifier.clearExportMessages();
      }

      final prevAlertIds = <String>{
        for (final alert in previous?.activeAlerts ?? const <AnomalyAlert>[])
          alert.alertId,
      };
      final nextAlert = next.activeAlerts.firstOrNull;
      if (nextAlert != null && !prevAlertIds.contains(nextAlert.alertId)) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              'Alerta de anomalia: ${nextAlert.reasonLabel} (${nextAlert.currentCount} eventos)',
            ),
          ),
        );
      }
    });

    final user = authState.user;
    final isCompactViewport = MediaQuery.sizeOf(context).width < 600;

    return Scaffold(
      appBar: DsAppBar(
        title: 'Dashboard Analítico',
        subtitle: user != null ? '${user.name} • ${user.email}' : null,
        actions: [
          if (!isCompactViewport) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
              child: Center(
                child: _ConnectionStatusBadge(
                  status: dashState.connectionStatus,
                ),
              ),
            ),
            if (user != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
                child: Center(
                  child: _UserRoleBadge(role: user.role),
                ),
              ),
          ],
          IconButton(
            tooltip: 'Voltar ao aplicativo público',
            icon: const Icon(Icons.home_outlined),
            onPressed: () => GoRouter.maybeOf(context)?.go(AppRoutes.home),
          ),
          IconButton(
            key: const Key('admin_logout_button'),
            tooltip: 'Sair',
            icon: const Icon(Icons.logout),
            onPressed: () async {
              await ref.read(authNotifierProvider.notifier).logout();
              if (context.mounted) {
                GoRouter.maybeOf(context)?.go(AppRoutes.adminLogin);
              }
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: AppSpacing.pagePadding,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1200),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _DashboardToolbar(
                  selectedTab: _selectedTab,
                  selectedWindow: dashState.window,
                  lastHeartbeatAt: dashState.lastHeartbeatAt,
                  connectionStatus:
                      isCompactViewport ? dashState.connectionStatus : null,
                  userRole: isCompactViewport ? user?.role : null,
                  onSelectTab: (tab) => setState(() => _selectedTab = tab),
                  onSelectWindow: dashNotifier.setWindow,
                ),
                const SizedBox(height: AppSpacing.md),
                if (dashState.activeAlerts.isNotEmpty) ...[
                  _AnomalyAlertsPanel(
                    alerts: dashState.activeAlerts,
                    onDismiss: dashNotifier.dismissAlert,
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                if (_selectedTab == _DashboardTab.realtime)
                  _RealtimeSection(state: dashState)
                else
                  _HistoricalAndExportSection(
                    state: dashState,
                    onSelectGranularity: (granularity) =>
                        dashNotifier.loadHistorical(granularity: granularity),
                    onPickDateRange: () => _pickDateRange(dashState),
                    onClearDateRange: () =>
                        dashNotifier.loadHistorical(clearDateRange: true),
                    onTogglePublicOnly: dashNotifier.setExportPublicOnly,
                    onExport: dashNotifier.exportMetrics,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ConnectionStatusBadge extends StatelessWidget {
  final WsConnectionStatus status;

  const _ConnectionStatusBadge({required this.status});

  @override
  Widget build(BuildContext context) {
    final (tone, icon) = switch (status) {
      WsConnectionStatus.live => (DsBadgeTone.success, Icons.sensors),
      WsConnectionStatus.connecting => (DsBadgeTone.info, Icons.sync),
      WsConnectionStatus.reconnecting => (
          DsBadgeTone.warning,
          Icons.sync_problem_outlined,
        ),
      WsConnectionStatus.disconnected => (
          DsBadgeTone.error,
          Icons.portable_wifi_off_outlined,
        ),
    };
    return DsBadge(
      key: const Key('ws_connection_status_badge'),
      label: status.label,
      tone: tone,
      icon: icon,
    );
  }
}

class _UserRoleBadge extends StatelessWidget {
  final AdminRole role;

  const _UserRoleBadge({required this.role});

  @override
  Widget build(BuildContext context) {
    return DsBadge(
      label: role.label,
      tone: role == AdminRole.coordenador
          ? DsBadgeTone.primary
          : DsBadgeTone.info,
      icon: role == AdminRole.coordenador
          ? Icons.verified_user_outlined
          : Icons.edit_outlined,
    );
  }
}

class _DashboardToolbar extends StatelessWidget {
  final _DashboardTab selectedTab;
  final MetricsWindow selectedWindow;
  final DateTime? lastHeartbeatAt;
  final WsConnectionStatus? connectionStatus;
  final AdminRole? userRole;
  final ValueChanged<_DashboardTab> onSelectTab;
  final ValueChanged<MetricsWindow> onSelectWindow;

  const _DashboardToolbar({
    required this.selectedTab,
    required this.selectedWindow,
    required this.lastHeartbeatAt,
    this.connectionStatus,
    this.userRole,
    required this.onSelectTab,
    required this.onSelectWindow,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return DsCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (connectionStatus != null || userRole != null) ...[
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: [
                if (connectionStatus != null)
                  _ConnectionStatusBadge(status: connectionStatus!),
                if (userRole != null) _UserRoleBadge(role: userRole!),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  DsChip(
                    key: const Key('dashboard_tab_realtime'),
                    label: 'Tempo Real',
                    icon: Icons.bolt_outlined,
                    selected: selectedTab == _DashboardTab.realtime,
                    onSelected: (_) => onSelectTab(_DashboardTab.realtime),
                  ),
                  DsChip(
                    key: const Key('dashboard_tab_historical'),
                    label: 'Histórico e Exportação',
                    icon: Icons.timeline_outlined,
                    selected: selectedTab == _DashboardTab.historical,
                    onSelected: (_) => onSelectTab(_DashboardTab.historical),
                  ),
                ],
              ),
              if (selectedTab == _DashboardTab.realtime)
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'Janela:',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    for (final window in MetricsWindow.values)
                      DsChip(
                        key: Key('window_chip_${window.apiValue}'),
                        label: window.label,
                        selected: selectedWindow == window,
                        onSelected: (_) => onSelectWindow(window),
                      ),
                    if (lastHeartbeatAt != null)
                      Text(
                        'Último sinal: ${_formatTime(lastHeartbeatAt!)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AnomalyAlertsPanel extends StatelessWidget {
  final List<AnomalyAlert> alerts;
  final ValueChanged<String> onDismiss;

  const _AnomalyAlertsPanel({
    required this.alerts,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final alert in alerts) ...[
          Semantics(
            liveRegion: true,
            child: Container(
              key: Key('anomaly_alert_${alert.alertId}'),
              margin: const EdgeInsets.only(bottom: AppSpacing.sm),
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: colorScheme.errorContainer,
                borderRadius: AppRadius.borderMd,
                border: Border.all(color: colorScheme.error),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.warning_amber_rounded,
                    color: colorScheme.onErrorContainer,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Alerta de Anomalia • ${alert.reasonLabel}',
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: colorScheme.onErrorContainer,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          'Volume atual: ${alert.currentCount} | '
                          'Média móvel: ${alert.movingAverage.toStringAsFixed(2)} | '
                          'Z-score: ${alert.zScore?.toStringAsFixed(2) ?? 'N/A'} | '
                          'Instante: ${_formatTime(alert.detectedAt)}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onErrorContainer,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    key: Key('dismiss_alert_${alert.alertId}'),
                    tooltip: 'Dispensar alerta',
                    icon: Icon(
                      Icons.close,
                      color: colorScheme.onErrorContainer,
                    ),
                    onPressed: () => onDismiss(alert.alertId),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _RealtimeSection extends StatelessWidget {
  final DashboardState state;

  const _RealtimeSection({required this.state});

  @override
  Widget build(BuildContext context) {
    final snapshot = state.snapshot;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    if (snapshot == null && state.isLoadingSnapshot) {
      return const Padding(
        padding: EdgeInsets.all(AppSpacing.xl),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (snapshot == null && state.snapshotError != null) {
      return DsCard.institutional(
        title: 'Falha ao carregar métricas em tempo real',
        leading: Icon(Icons.error_outline, color: colorScheme.error),
        body: Text(state.snapshotError!, style: theme.textTheme.bodyMedium),
      );
    }

    if (snapshot == null) {
      return DsCard.institutional(
        title: 'Aguardando métricas em tempo real',
        leading: Icon(Icons.sensors, color: colorScheme.primary),
        body: Text(
          'Conectando ao fluxo analítico do Gateway...',
          style: theme.textTheme.bodyMedium,
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _KpiGrid(snapshot: snapshot),
        const SizedBox(height: AppSpacing.md),
        LayoutBuilder(
          builder: (context, constraints) {
            final twoColumns = constraints.maxWidth >= 820;
            final topContentsCard = _TopContentsCard(
              items: snapshot.topContents,
              window: state.window,
            );
            final quizCard = _QuizDistributionCard(
              distribution: snapshot.quizDistribution,
            );
            if (twoColumns) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: topContentsCard),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(child: quizCard),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                topContentsCard,
                const SizedBox(height: AppSpacing.md),
                quizCard,
              ],
            );
          },
        ),
        const SizedBox(height: AppSpacing.md),
        _EventCheckinsCard(eventCheckins: snapshot.eventCheckins),
      ],
    );
  }
}

class _KpiGrid extends StatelessWidget {
  final RealtimeSnapshot snapshot;

  const _KpiGrid({required this.snapshot});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final customColors = context.customColors;

    final cards = [
      _KpiCard(
        title: 'Visitantes Ativos',
        value: '${snapshot.activeVisitors}',
        subtitle: 'Janela ${snapshot.window}',
        icon: Icons.people_outline,
        accentColor: colorScheme.primary,
      ),
      _KpiCard(
        title: 'Total de Eventos',
        value: '${snapshot.totalEvents}',
        subtitle: 'Interações agregadas',
        icon: Icons.analytics_outlined,
        accentColor: customColors.info,
      ),
      _KpiCard(
        title: 'Contagem do Estande',
        value: '${snapshot.standVisitorCount}',
        subtitle: 'Nó sensor simulado',
        icon: Icons.sensors_outlined,
        accentColor: customColors.success,
      ),
      _KpiCard(
        title: 'Presenças em Eventos',
        value: '${snapshot.totalEventCheckins}',
        subtitle: '${snapshot.eventCheckins.length} evento(s)',
        icon: Icons.how_to_reg_outlined,
        accentColor: customColors.warning,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 900
            ? 4
            : constraints.maxWidth >= 560
                ? 2
                : 1;
        final itemWidth =
            (constraints.maxWidth - (AppSpacing.md * (columns - 1))) / columns;
        return Wrap(
          spacing: AppSpacing.md,
          runSpacing: AppSpacing.md,
          children: [
            for (final card in cards)
              SizedBox(width: itemWidth, child: card),
          ],
        );
      },
    );
  }
}

class _KpiCard extends StatelessWidget {
  final String title;
  final String value;
  final String subtitle;
  final IconData icon;
  final Color accentColor;

  const _KpiCard({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return DsCard(
      accentColor: accentColor,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: accentColor, size: 20),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            value,
            style: theme.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            subtitle,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _TopContentsCard extends StatelessWidget {
  final List<TopContentItem> items;
  final MetricsWindow window;

  const _TopContentsCard({
    required this.items,
    required this.window,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final maxCount = items.isEmpty
        ? 1
        : items
            .map((e) => e.accessCount)
            .reduce((a, b) => a > b ? a : b)
            .clamp(1, 1 << 30);

    return DsCard.institutional(
      title: 'Conteúdos Mais Acessados (RF20)',
      subtitle: 'Ranking na janela de ${window.label}',
      leading: Icon(Icons.bar_chart_outlined, color: colorScheme.primary),
      body: items.isEmpty
          ? Text(
              'Nenhum acesso registrado nesta janela.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            )
          : Column(
              children: [
                for (final item in items) ...[
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                item.screenName,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Text(
                              '${item.accessCount}',
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: colorScheme.primary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        ClipRRect(
                          borderRadius: AppRadius.borderFull,
                          child: LinearProgressIndicator(
                            value: item.accessCount / maxCount,
                            minHeight: 8,
                            backgroundColor:
                                colorScheme.surfaceContainerHighest,
                            color: colorScheme.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
    );
  }
}

class _QuizDistributionCard extends StatelessWidget {
  final Map<String, QuizProfileMetric> distribution;

  const _QuizDistributionCard({required this.distribution});

  static String _profileLabel(String key) => switch (key) {
        'frontend_mobile' => 'Frontend & Mobile',
        'backend_dados' => 'Backend & Dados',
        'infra_iot' => 'Infraestrutura & IoT',
        'fullstack' => 'Fullstack Multiplataforma',
        _ => key,
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final customColors = context.customColors;
    final palette = <(Color, Color)>[
      (colorScheme.primary, colorScheme.onPrimary),
      (customColors.info, customColors.onInfo),
      (customColors.success, customColors.onSuccess),
      (customColors.warning, customColors.onWarning),
      (colorScheme.secondary, colorScheme.onSecondary),
    ];
    final entries = distribution.entries.toList(growable: false);

    return DsCard.institutional(
      title: 'Distribuição do Quiz Vocacional (RF21)',
      subtitle: 'Perfis predominantes nas respostas recentes',
      leading: Icon(Icons.pie_chart_outline, color: colorScheme.primary),
      body: entries.isEmpty
          ? Text(
              'Nenhuma submissão de quiz registrada nesta janela.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            )
          : Column(
              children: [
                SizedBox(
                  height: 190,
                  child: PieChart(
                    PieChartData(
                      sectionsSpace: 2,
                      centerSpaceRadius: 36,
                      sections: [
                        for (var i = 0; i < entries.length; i++)
                          PieChartSectionData(
                            value: entries[i].value.count.toDouble(),
                            title:
                                '${entries[i].value.percentage.toStringAsFixed(0)}%',
                            color: palette[i % palette.length].$1,
                            radius: 54,
                            titleStyle: theme.textTheme.labelMedium?.copyWith(
                              color: palette[i % palette.length].$2,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Wrap(
                  spacing: AppSpacing.md,
                  runSpacing: AppSpacing.xs,
                  children: [
                    for (var i = 0; i < entries.length; i++)
                      Semantics(
                        label:
                            '${_profileLabel(entries[i].key)}: ${entries[i].value.count} respostas, ${entries[i].value.percentage.toStringAsFixed(1)} por cento',
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 12,
                              height: 12,
                              decoration: BoxDecoration(
                                color: palette[i % palette.length].$1,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: AppSpacing.xs),
                            Flexible(
                              child: Text(
                                '${_profileLabel(entries[i].key)} (${entries[i].value.count} • ${entries[i].value.percentage.toStringAsFixed(1)}%)',
                                style: theme.textTheme.bodySmall,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ],
            ),
    );
  }
}

class _EventCheckinsCard extends StatelessWidget {
  final Map<String, int> eventCheckins;

  const _EventCheckinsCard({required this.eventCheckins});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final entries = eventCheckins.entries.toList(growable: false)
      ..sort((a, b) => b.value.compareTo(a.value));

    return DsCard.institutional(
      title: 'Presenças por Evento (RF19)',
      subtitle: 'Check-ins validados por evento institucional',
      leading: Icon(Icons.event_available_outlined, color: colorScheme.primary),
      body: entries.isEmpty
          ? Text(
              'Nenhum check-in em evento registrado nesta janela.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final entry in entries)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: AppSpacing.xs,
                    ),
                    child: Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.xs,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.qr_code_2_outlined, size: 18),
                            const SizedBox(width: AppSpacing.xs),
                            Flexible(
                              child: Text(
                                entry.key,
                                style: theme.textTheme.bodyMedium,
                              ),
                            ),
                          ],
                        ),
                        DsBadge(
                          label: '${entry.value} check-in(s)',
                          tone: DsBadgeTone.success,
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}

class _HistoricalAndExportSection extends StatelessWidget {
  final DashboardState state;
  final ValueChanged<MetricsGranularity> onSelectGranularity;
  final VoidCallback onPickDateRange;
  final VoidCallback onClearDateRange;
  final ValueChanged<bool> onTogglePublicOnly;
  final ValueChanged<ExportFormat> onExport;

  const _HistoricalAndExportSection({
    required this.state,
    required this.onSelectGranularity,
    required this.onPickDateRange,
    required this.onClearDateRange,
    required this.onTogglePublicOnly,
    required this.onExport,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final series = _aggregateByBucket(state.historical?.items ?? const []);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DsCard.institutional(
          title: 'Série Histórica de Interações',
          subtitle: 'Agregação contínua no TimescaleDB (por hora ou por dia)',
          leading: Icon(Icons.show_chart, color: colorScheme.primary),
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  for (final gran in MetricsGranularity.values)
                    DsChip(
                      key: Key('granularity_chip_${gran.apiValue}'),
                      label: gran.label,
                      selected: state.granularity == gran,
                      onSelected: (_) => onSelectGranularity(gran),
                    ),
                  DsButton(
                    key: const Key('historical_date_range_button'),
                    label: state.fromDate != null && state.toDate != null
                        ? '${_formatDate(state.fromDate!)} – ${_formatDate(state.toDate!)}'
                        : 'Filtrar período',
                    variant: DsButtonVariant.outlined,
                    size: DsButtonSize.small,
                    icon: Icons.date_range_outlined,
                    onPressed: onPickDateRange,
                  ),
                  if (state.fromDate != null || state.toDate != null)
                    DsButton(
                      label: 'Limpar período',
                      variant: DsButtonVariant.text,
                      size: DsButtonSize.small,
                      onPressed: onClearDateRange,
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              if (state.isLoadingHistorical)
                const Padding(
                  padding: EdgeInsets.all(AppSpacing.lg),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (state.historicalError != null)
                Text(
                  state.historicalError!,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colorScheme.error,
                  ),
                )
              else if (series.isEmpty)
                Text(
                  'Sem dados históricos para o período selecionado.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                )
              else
                Semantics(
                  label:
                      'Gráfico histórico de interações (${state.granularity.label}) com ${series.length} ponto(s) no período selecionado',
                  child: SizedBox(
                    height: 240,
                    child: LineChart(
                      LineChartData(
                        gridData: const FlGridData(show: true),
                        borderData: FlBorderData(
                          show: true,
                          border: Border.all(color: colorScheme.outlineVariant),
                        ),
                        titlesData: FlTitlesData(
                          topTitles: const AxisTitles(
                            sideTitles: SideTitles(showTitles: false),
                          ),
                          rightTitles: const AxisTitles(
                            sideTitles: SideTitles(showTitles: false),
                          ),
                          bottomTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              reservedSize: 28,
                              interval: series.length > 4
                                  ? (series.length / 4).ceilToDouble()
                                  : 1,
                              getTitlesWidget: (value, _) {
                                final idx = value.toInt();
                                if (idx < 0 || idx >= series.length) {
                                  return const SizedBox.shrink();
                                }
                                final dt = series[idx].bucket.toLocal();
                                final label =
                                    state.granularity == MetricsGranularity.hour
                                        ? '${dt.hour.toString().padLeft(2, '0')}h'
                                        : '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}';
                                return Padding(
                                  padding: const EdgeInsets.only(
                                    top: AppSpacing.xs,
                                  ),
                                  child: Text(
                                    label,
                                    style: theme.textTheme.labelSmall,
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                        lineBarsData: [
                          LineChartBarData(
                            isCurved: true,
                            color: colorScheme.primary,
                            barWidth: 3,
                            dotData: const FlDotData(show: true),
                            belowBarData: BarAreaData(
                              show: true,
                              color: colorScheme.primary.withValues(alpha: 0.12),
                            ),
                            spots: [
                              for (var i = 0; i < series.length; i++)
                                FlSpot(
                                  i.toDouble(),
                                  series[i].totalEvents.toDouble(),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        DsCard.institutional(
          title: 'Exportação de Métricas Agregadas (RF24)',
          subtitle:
              'Exporta os dados agregados respeitando granularidade e período ativos.',
          leading: Icon(Icons.download_outlined, color: colorScheme.primary),
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SwitchListTile(
                key: const Key('export_public_only_switch'),
                contentPadding: EdgeInsets.zero,
                title: const Text('Apenas dados públicos anonimizados (RN08)'),
                subtitle: const Text(
                  'Aplica o corte mínimo de anonimização antes da exportação.',
                ),
                value: state.exportPublicOnly,
                onChanged: state.isExporting ? null : onTogglePublicOnly,
              ),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  DsButton(
                    key: const Key('export_csv_button'),
                    label: 'Exportar CSV',
                    icon: Icons.table_chart_outlined,
                    isLoading: state.isExporting,
                    onPressed: state.isExporting
                        ? null
                        : () => onExport(ExportFormat.csv),
                  ),
                  DsButton(
                    key: const Key('export_json_button'),
                    label: 'Exportar JSON',
                    variant: DsButtonVariant.secondary,
                    icon: Icons.data_object_outlined,
                    isLoading: state.isExporting,
                    onPressed: state.isExporting
                        ? null
                        : () => onExport(ExportFormat.json),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  List<({DateTime bucket, int totalEvents})> _aggregateByBucket(
    List<HistoricalMetricItem> items,
  ) {
    final totals = <DateTime, int>{};
    for (final item in items) {
      totals[item.bucket] = (totals[item.bucket] ?? 0) + item.eventCount;
    }
    final sorted = totals.entries.toList(growable: false)
      ..sort((a, b) => a.key.compareTo(b.key));
    return [
      for (final entry in sorted) (bucket: entry.key, totalEvents: entry.value),
    ];
  }
}

String _formatTime(DateTime dt) {
  final local = dt.toLocal();
  final h = local.hour.toString().padLeft(2, '0');
  final m = local.minute.toString().padLeft(2, '0');
  final s = local.second.toString().padLeft(2, '0');
  return '$h:$m:$s';
}

String _formatDate(DateTime dt) {
  final local = dt.toLocal();
  final d = local.day.toString().padLeft(2, '0');
  final m = local.month.toString().padLeft(2, '0');
  return '$d/$m/${local.year}';
}
