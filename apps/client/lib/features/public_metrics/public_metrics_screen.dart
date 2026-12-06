import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design_system/design_system.dart';
import '../public_content/presentation/widgets/public_content_states.dart';
import 'public_metrics_models.dart';
import 'public_metrics_notifier.dart';

class PublicMetricsScreen extends ConsumerStatefulWidget {
  const PublicMetricsScreen({super.key});

  @override
  ConsumerState<PublicMetricsScreen> createState() =>
      _PublicMetricsScreenState();
}

class _PublicMetricsScreenState extends ConsumerState<PublicMetricsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(publicMetricsProvider.notifier).start();
      }
    });
  }

  Future<void> _openDataDictionary() async {
    await showDialog<void>(
      context: context,
      builder: (context) => const _DataDictionaryDialog(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(publicMetricsProvider);
    final notifier = ref.read(publicMetricsProvider.notifier);

    ref.listen<PublicMetricsState>(publicMetricsProvider, (previous, next) {
      if (!mounted) return;
      final messenger = ScaffoldMessenger.maybeOf(context);
      if (messenger == null) return;

      if (next.exportFeedback != null &&
          next.exportFeedback != previous?.exportFeedback) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(next.exportFeedback!)));
        notifier.clearExportMessages();
      } else if (next.exportError != null &&
          next.exportError != previous?.exportError) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(next.exportError!)));
        notifier.clearExportMessages();
      }
    });

    final historicalItems = (state.publicMetrics?.items ?? const <HistoricalMetricItem>[])
        .where((item) => item.eventCount >= kPublicMinGroupSize)
        .toList(growable: false);

    final topContents = _resolveTopContents(state.realtime, historicalItems);
    final quizDistribution =
        _resolveQuizDistribution(state.realtime, historicalItems);
    final eventCheckins =
        _resolveEventCheckins(state.realtime, historicalItems);
    final historicalSeries = _aggregateByBucket(historicalItems);

    final hasDataLoaded =
        state.realtime != null || state.publicMetrics != null;
    final hasAnySuppressedGroup =
        (state.realtime?.suppressedBelowThreshold ?? false) ||
            (hasDataLoaded &&
                (topContents.isEmpty ||
                    quizDistribution.isEmpty ||
                    eventCheckins.isEmpty ||
                    historicalSeries.isEmpty));

    return PublicPageFrame(
      onRefresh: () => notifier.loadMetrics(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _PublicMetricsHeader(
            connectionStatus: state.connectionStatus,
            lastHeartbeatAt: state.lastHeartbeatAt,
            isLoading: state.isLoading,
            onRefresh: () => notifier.loadMetrics(),
          ),
          const SizedBox(height: AppSpacing.md),
          _PublicKpiGrid(realtime: state.realtime),
          if (hasAnySuppressedGroup) ...[
            const SizedBox(height: AppSpacing.md),
            const _SuppressionTransparencyCard(),
          ],
          const SizedBox(height: AppSpacing.md),
          LayoutBuilder(
            builder: (context, constraints) {
              final twoColumns = constraints.maxWidth >= 820;
              final topCard = _PublicTopContentsCard(items: topContents);
              final quizCard =
                  _PublicQuizDistributionCard(distribution: quizDistribution);
              if (twoColumns) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: topCard),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(child: quizCard),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  topCard,
                  const SizedBox(height: AppSpacing.md),
                  quizCard,
                ],
              );
            },
          ),
          const SizedBox(height: AppSpacing.md),
          _PublicEventCheckinsCard(eventCheckins: eventCheckins),
          const SizedBox(height: AppSpacing.md),
          _PublicHistoricalSeriesCard(
            granularity: state.granularity,
            series: historicalSeries,
            isLoading: state.isLoading,
            errorMessage: state.errorMessage,
            onSelectGranularity: (granularity) =>
                notifier.loadMetrics(granularity: granularity),
            onRetry: () => notifier.loadMetrics(),
          ),
          const SizedBox(height: AppSpacing.md),
          _OpenDataSectionCard(
            granularity: state.granularity,
            isExporting: state.isExporting,
            onExport: notifier.exportData,
            onOpenDictionary: _openDataDictionary,
          ),
        ],
      ),
    );
  }
}

class _PublicMetricsHeader extends StatelessWidget {
  final WsConnectionStatus connectionStatus;
  final DateTime? lastHeartbeatAt;
  final bool isLoading;
  final VoidCallback onRefresh;

  const _PublicMetricsHeader({
    required this.connectionStatus,
    required this.lastHeartbeatAt,
    required this.isLoading,
    required this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return DsCard.institutional(
      title: 'Painel Público de Métricas e Transparência',
      subtitle:
          'Indicadores agregados em tempo real e dados históricos anonimizados (RN08 / LGPD).',
      leading: Icon(Icons.insights_outlined, color: colorScheme.primary),
      body: Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: [
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _PublicConnectionBadge(status: connectionStatus),
              const DsBadge(
                label: 'k-anonimato ≥ $kPublicMinGroupSize',
                tone: DsBadgeTone.info,
                icon: Icons.privacy_tip_outlined,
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
          DsButton(
            key: const Key('public_metrics_refresh_button'),
            label: 'Atualizar',
            icon: Icons.refresh,
            variant: DsButtonVariant.outlined,
            size: DsButtonSize.small,
            isLoading: isLoading,
            onPressed: isLoading ? null : onRefresh,
          ),
        ],
      ),
    );
  }
}

class _PublicConnectionBadge extends StatelessWidget {
  final WsConnectionStatus status;

  const _PublicConnectionBadge({required this.status});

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
          DsBadgeTone.neutral,
          Icons.portable_wifi_off_outlined,
        ),
    };
    return DsBadge(
      key: const Key('public_ws_status_badge'),
      label: status.label,
      tone: tone,
      icon: icon,
    );
  }
}

class _PublicKpiGrid extends StatelessWidget {
  final PublicRealtimeSnapshot? realtime;

  const _PublicKpiGrid({required this.realtime});

  String _formatPublicCount(int? value, {required bool allowNumeric}) {
    if (realtime == null) {
      return 'Aguardando';
    }
    if (!allowNumeric || value == null || value < kPublicMinGroupSize) {
      return 'Suprimido (< $kPublicMinGroupSize)';
    }
    return '$value';
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final customColors = context.customColors;
    final snap = realtime;

    final cards = [
      _PublicKpiCard(
        key: const Key('kpi_active_visitors'),
        title: 'Visitantes Ativos',
        value: _formatPublicCount(
          snap?.activeVisitors,
          allowNumeric: snap?.canShowNumericActiveVisitors ?? false,
        ),
        subtitle: snap != null
            ? 'Janela ${snap.window} • RN08'
            : 'Fluxo público 5m',
        icon: Icons.people_outline,
        accentColor: colorScheme.primary,
      ),
      _PublicKpiCard(
        key: const Key('kpi_total_events'),
        title: 'Total de Eventos',
        value: _formatPublicCount(
          snap?.totalEvents,
          allowNumeric: (snap?.totalEvents ?? 0) >= kPublicMinGroupSize,
        ),
        subtitle: 'Interações agregadas',
        icon: Icons.analytics_outlined,
        accentColor: customColors.info,
      ),
      _PublicKpiCard(
        key: const Key('kpi_stand_visitors'),
        title: 'Visitantes no Estande',
        value: _formatPublicCount(
          snap?.standVisitorCount,
          allowNumeric: (snap?.standVisitorCount ?? 0) >= kPublicMinGroupSize,
        ),
        subtitle: 'Nó sensor institucional',
        icon: Icons.sensors_outlined,
        accentColor: customColors.success,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 820
            ? 3
            : constraints.maxWidth >= 560
                ? 2
                : 1;
        final itemWidth =
            (constraints.maxWidth - (AppSpacing.md * (columns - 1))) / columns;
        return Wrap(
          spacing: AppSpacing.md,
          runSpacing: AppSpacing.md,
          children: [
            for (final card in cards) SizedBox(width: itemWidth, child: card),
          ],
        );
      },
    );
  }
}

class _PublicKpiCard extends StatelessWidget {
  final String title;
  final String value;
  final String subtitle;
  final IconData icon;
  final Color accentColor;

  const _PublicKpiCard({
    super.key,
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
            style: theme.textTheme.headlineSmall?.copyWith(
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

class _SuppressionTransparencyCard extends StatelessWidget {
  const _SuppressionTransparencyCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final customColors = context.customColors;

    return Semantics(
      liveRegion: true,
      child: DsCard(
        key: const Key('rn08_suppression_card'),
        accentColor: customColors.info,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.shield_outlined, color: customColors.info),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Transparência de Supressão (RN08 / LGPD)',
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: colorScheme.onSurface,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Valores e agrupamentos com menos de 10 registros são suprimidos automaticamente para garantir o anonimato dos visitantes (k-anonimato ≥ $kPublicMinGroupSize, RN08 / RNF16).',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PublicTopContentsCard extends StatelessWidget {
  final List<TopContentItem> items;

  const _PublicTopContentsCard({required this.items});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return DsCard.institutional(
      title: 'Conteúdos Mais Acessados',
      subtitle: 'Grupos públicos com ≥ $kPublicMinGroupSize acessos',
      leading: Icon(Icons.bar_chart_outlined, color: colorScheme.primary),
      body: items.isEmpty
          ? Text(
              'Nenhum conteúdo atingiu o limiar mínimo de $kPublicMinGroupSize acessos (RN08).',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  label:
                      'Gráfico de barras dos conteúdos mais acessados com ${items.length} item(ns)',
                  child: SizedBox(
                    height: 190,
                    child: _IndexedBarChart(
                      values: [
                        for (final item in items) item.accessCount.toDouble(),
                      ],
                      labels: [for (final item in items) item.screenName],
                      barColor: colorScheme.primary,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                for (var i = 0; i < items.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                    child: Row(
                      children: [
                        DsBadge(
                          label: '#${i + 1}',
                          tone: DsBadgeTone.primary,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Text(
                            items[i].screenName,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Text(
                          '${items[i].accessCount}',
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: colorScheme.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}

class _PublicQuizDistributionCard extends StatelessWidget {
  final Map<String, QuizProfileMetric> distribution;

  const _PublicQuizDistributionCard({required this.distribution});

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
      title: 'Distribuição de Afinidade Vocacional',
      subtitle: 'Perfis com ≥ $kPublicMinGroupSize respostas anonimizadas',
      leading: Icon(Icons.pie_chart_outline, color: colorScheme.primary),
      body: entries.isEmpty
          ? Text(
              'Nenhum perfil vocacional atingiu o limiar mínimo de $kPublicMinGroupSize respostas (RN08).',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            )
          : Column(
              children: [
                SizedBox(
                  height: 190,
                  child: Semantics(
                    label: 'Gráfico de distribuição de afinidade vocacional',
                    excludeSemantics: true,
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

class _PublicEventCheckinsCard extends StatelessWidget {
  final Map<String, int> eventCheckins;

  const _PublicEventCheckinsCard({required this.eventCheckins});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final customColors = context.customColors;
    final entries = eventCheckins.entries.toList(growable: false)
      ..sort((a, b) => b.value.compareTo(a.value));

    return DsCard.institutional(
      title: 'Presenças por Evento',
      subtitle: 'Eventos públicos com ≥ $kPublicMinGroupSize check-ins',
      leading: Icon(Icons.event_available_outlined, color: colorScheme.primary),
      body: entries.isEmpty
          ? Text(
              'Nenhum evento atingiu o limiar mínimo de $kPublicMinGroupSize presenças (RN08).',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  label:
                      'Gráfico de barras de presenças por evento com ${entries.length} evento(s)',
                  child: SizedBox(
                    height: 190,
                    child: _IndexedBarChart(
                      values: [
                        for (final entry in entries) entry.value.toDouble(),
                      ],
                      labels: [for (final entry in entries) entry.key],
                      barColor: customColors.success,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                for (var i = 0; i < entries.length; i++)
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
                            DsBadge(
                              label: '#${i + 1}',
                              tone: DsBadgeTone.neutral,
                            ),
                            const SizedBox(width: AppSpacing.xs),
                            Flexible(
                              child: Text(
                                entries[i].key,
                                style: theme.textTheme.bodyMedium,
                              ),
                            ),
                          ],
                        ),
                        DsBadge(
                          label: '${entries[i].value} check-in(s)',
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

class _IndexedBarChart extends StatelessWidget {
  final List<double> values;
  final List<String> labels;
  final Color barColor;

  const _IndexedBarChart({
    required this.values,
    required this.labels,
    required this.barColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final maxValue = values.isEmpty
        ? 10.0
        : values.reduce((a, b) => a > b ? a : b) * 1.15;

    return BarChart(
      BarChartData(
        maxY: maxValue < 10 ? 10 : maxValue,
        gridData: const FlGridData(show: true),
        borderData: FlBorderData(
          show: true,
          border: Border.all(color: colorScheme.outlineVariant),
        ),
        barTouchData: BarTouchData(
          enabled: true,
          touchTooltipData: BarTouchTooltipData(
            getTooltipColor: (_) => colorScheme.inverseSurface,
            getTooltipItem: (group, groupIndex, rod, rodIndex) {
              final label = groupIndex >= 0 && groupIndex < labels.length
                  ? labels[groupIndex]
                  : '';
              return BarTooltipItem(
                '$label\n${rod.toY.toInt()}',
                (theme.textTheme.labelSmall ??
                        DefaultTextStyle.of(context).style)
                    .copyWith(
                  color: colorScheme.onInverseSurface,
                ),
              );
            },
          ),
        ),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 40,
              getTitlesWidget: (value, _) => Center(
                child: Text(
                  value.toInt().toString(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall,
                ),
              ),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 32,
              getTitlesWidget: (value, _) {
                final idx = value.toInt();
                if (idx < 0 || idx >= labels.length) {
                  return const SizedBox.shrink();
                }
                return Center(
                  child: Text(
                    '#${idx + 1}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall,
                  ),
                );
              },
            ),
          ),
        ),
        barGroups: [
          for (var i = 0; i < values.length; i++)
            BarChartGroupData(
              x: i,
              barRods: [
                BarChartRodData(
                  toY: values[i],
                  color: barColor,
                  width: 20,
                  borderRadius: AppRadius.borderXs,
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _PublicHistoricalSeriesCard extends StatelessWidget {
  final MetricsGranularity granularity;
  final List<({DateTime bucket, int totalEvents})> series;
  final bool isLoading;
  final String? errorMessage;
  final ValueChanged<MetricsGranularity> onSelectGranularity;
  final VoidCallback onRetry;

  const _PublicHistoricalSeriesCard({
    required this.granularity,
    required this.series,
    required this.isLoading,
    required this.errorMessage,
    required this.onSelectGranularity,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return DsCard.institutional(
      title: 'Série Histórica Agregada',
      subtitle: 'Evolução de interações públicas (por dia ou por hora)',
      leading: Icon(Icons.show_chart, color: colorScheme.primary),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Granularidade:',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              for (final gran in [
                MetricsGranularity.day,
                MetricsGranularity.hour,
              ])
                DsChip(
                  key: Key('public_granularity_chip_${gran.apiValue}'),
                  label: gran.label,
                  selected: granularity == gran,
                  onSelected: (_) => onSelectGranularity(gran),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          if (isLoading && series.isEmpty)
            const Padding(
              padding: EdgeInsets.all(AppSpacing.lg),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (errorMessage != null && series.isEmpty)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  errorMessage!,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colorScheme.error,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                DsButton(
                  label: 'Tentar novamente',
                  icon: Icons.refresh,
                  size: DsButtonSize.small,
                  variant: DsButtonVariant.outlined,
                  onPressed: onRetry,
                ),
              ],
            )
          else if (series.isEmpty)
            Text(
              'Nenhum registro histórico atingiu o limiar mínimo de $kPublicMinGroupSize interações (RN08).',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            )
          else
            Semantics(
              label:
                  'Gráfico histórico público (${granularity.label}) com ${series.length} ponto(s)',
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
                      leftTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 40,
                          getTitlesWidget: (value, _) => Center(
                            child: Text(
                              value.toInt().toString(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall,
                            ),
                          ),
                        ),
                      ),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 34,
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
                                granularity == MetricsGranularity.hour
                                    ? '${dt.hour.toString().padLeft(2, '0')}h'
                                    : '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}';
                            return Center(
                              child: Text(
                                label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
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
    );
  }
}

class _OpenDataSectionCard extends StatelessWidget {
  final MetricsGranularity granularity;
  final bool isExporting;
  final ValueChanged<ExportFormat> onExport;
  final VoidCallback onOpenDictionary;

  const _OpenDataSectionCard({
    required this.granularity,
    required this.isExporting,
    required this.onExport,
    required this.onOpenDictionary,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return DsCard.institutional(
      title: 'Dados Abertos (RNF03)',
      subtitle:
          'Download aberto e sem autenticação da série ${granularity.label.toLowerCase()} em conformidade com a RN08 (k-anonimato ≥ $kPublicMinGroupSize).',
      leading: Icon(Icons.public_outlined, color: colorScheme.primary),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Os arquivos exportados seguem os padrões abertos UTF-8, CSV (RFC 4180), JSON (RFC 8259), datas em ISO 8601 UTC e licença CC BY 4.0.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              DsButton(
                key: const Key('public_export_csv_button'),
                label: 'Baixar CSV',
                icon: Icons.table_chart_outlined,
                isLoading: isExporting,
                onPressed:
                    isExporting ? null : () => onExport(ExportFormat.csv),
              ),
              DsButton(
                key: const Key('public_export_json_button'),
                label: 'Baixar JSON',
                variant: DsButtonVariant.secondary,
                icon: Icons.data_object_outlined,
                isLoading: isExporting,
                onPressed:
                    isExporting ? null : () => onExport(ExportFormat.json),
              ),
              DsButton(
                key: const Key('open_data_dictionary_button'),
                label: 'Dicionário de Dados',
                variant: DsButtonVariant.outlined,
                icon: Icons.menu_book_outlined,
                onPressed: onOpenDictionary,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DataDictionaryDialog extends StatelessWidget {
  const _DataDictionaryDialog();

  static const List<({String name, String type, String description})> _fields =
      [
    (
      name: 'bucket',
      type: 'string (ISO 8601 UTC)',
      description: 'Início da janela temporal agregada (hora ou dia em UTC).',
    ),
    (
      name: 'category',
      type: 'string',
      description:
          'Categoria do evento agregado (interacao_tela, leitura_sensor, questionario_vocacional, presenca_evento ou contagem_estande).',
    ),
    (
      name: 'source',
      type: 'string',
      description:
          'Origem do evento (app_mobile, app_web, app_desktop ou sensor_simulator).',
    ),
    (
      name: 'screen_name',
      type: 'string',
      description: 'Rota/tela pública acessada (vazio quando não aplicável).',
    ),
    (
      name: 'event_ref_id',
      type: 'string',
      description:
          'Identificador do evento institucional no check-in (vazio quando não aplicável).',
    ),
    (
      name: 'quiz_profile',
      type: 'string',
      description:
          'Perfil vocacional predominante resultante do quiz (vazio quando não aplicável).',
    ),
    (
      name: 'event_count',
      type: 'integer (≥ 10)',
      description:
          'Quantidade total de eventos agregados no grupo (nunca inferior a 10).',
    ),
    (
      name: 'visitor_count_sum',
      type: 'integer (≥ 0)',
      description: 'Soma agregada da contagem de visitantes em eventos de sensor.',
    ),
    (
      name: 'avg_duration_seconds',
      type: 'number | null',
      description:
          'Tempo médio de permanência em segundos no grupo agregado, quando disponível.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final customColors = context.customColors;

    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.menu_book_outlined, color: colorScheme.primary),
          const SizedBox(width: AppSpacing.sm),
          const Expanded(child: Text('Dicionário de Dados Abertos')),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Campos do Conjunto de Dados',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              for (final field in _fields)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: Container(
                    padding: const EdgeInsets.all(AppSpacing.sm),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerLow,
                      borderRadius: AppRadius.borderSm,
                      border: Border.all(color: colorScheme.outlineVariant),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: AppSpacing.sm,
                          runSpacing: AppSpacing.xs,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              field.name,
                              style: theme.textTheme.titleSmall?.copyWith(
                                color: colorScheme.primary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            DsBadge(
                              label: field.type,
                              tone: DsBadgeTone.neutral,
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          field.description,
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Padrões Técnicos e Licença (RNF03)',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                '• Codificação: UTF-8\n'
                '• Formatos: CSV (RFC 4180) e JSON (RFC 8259)\n'
                '• Temporalidade: ISO 8601 UTC\n'
                '• Licença de uso: CC BY 4.0',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: AppSpacing.md),
              Container(
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  color: customColors.infoContainer,
                  borderRadius: AppRadius.borderSm,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Regras de Anonimização e LGPD (RN08 / RNF16)',
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: customColors.onInfoContainer,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      '• k-anonimato ≥ 10: grupos com menos de 10 registros são suprimidos antes da exposição pública ou exportação.\n'
                      '• Sem identificadores individuais: nenhum arquivo contém session_id, event_id, endereço IP ou dados pessoais.\n'
                      '• Política de retenção (RNF20): eventos brutos retidos por 90 dias e agregações horárias e diárias mantidas por 5 anos; janela máxima de consulta via API de 90 dias para granularidade por hora e 5 anos para granularidade por dia.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: customColors.onInfoContainer,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        DsButton(
          key: const Key('close_data_dictionary_button'),
          label: 'Fechar',
          variant: DsButtonVariant.text,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}

List<TopContentItem> _resolveTopContents(
  PublicRealtimeSnapshot? realtime,
  List<HistoricalMetricItem> historicalItems,
) {
  if (realtime != null) {
    return realtime.topContents
        .where((item) => item.accessCount >= kPublicMinGroupSize)
        .toList(growable: false);
  }
  final counts = <String, int>{};
  for (final item in historicalItems) {
    if (item.category == 'interacao_tela' && item.screenName.isNotEmpty) {
      counts[item.screenName] =
          (counts[item.screenName] ?? 0) + item.eventCount;
    }
  }
  final items = [
    for (final entry in counts.entries)
      if (entry.value >= kPublicMinGroupSize)
        TopContentItem(screenName: entry.key, accessCount: entry.value),
  ]..sort((a, b) => b.accessCount.compareTo(a.accessCount));
  return items;
}

Map<String, QuizProfileMetric> _resolveQuizDistribution(
  PublicRealtimeSnapshot? realtime,
  List<HistoricalMetricItem> historicalItems,
) {
  if (realtime != null) {
    return {
      for (final entry in realtime.quizDistribution.entries)
        if (entry.value.count >= kPublicMinGroupSize) entry.key: entry.value,
    };
  }
  final counts = <String, int>{};
  for (final item in historicalItems) {
    if (item.category == 'questionario_vocacional' &&
        item.quizProfile.isNotEmpty) {
      counts[item.quizProfile] =
          (counts[item.quizProfile] ?? 0) + item.eventCount;
    }
  }
  final filtered = {
    for (final entry in counts.entries)
      if (entry.value >= kPublicMinGroupSize) entry.key: entry.value,
  };
  final total = filtered.values.fold(0, (sum, v) => sum + v);
  if (total == 0) return const {};
  return {
    for (final entry in filtered.entries)
      entry.key: QuizProfileMetric(
        count: entry.value,
        percentage: (entry.value / total) * 100.0,
      ),
  };
}

Map<String, int> _resolveEventCheckins(
  PublicRealtimeSnapshot? realtime,
  List<HistoricalMetricItem> historicalItems,
) {
  if (realtime != null) {
    return {
      for (final entry in realtime.eventCheckins.entries)
        if (entry.value >= kPublicMinGroupSize) entry.key: entry.value,
    };
  }
  final counts = <String, int>{};
  for (final item in historicalItems) {
    if (item.category == 'presenca_evento' && item.eventRefId.isNotEmpty) {
      counts[item.eventRefId] =
          (counts[item.eventRefId] ?? 0) + item.eventCount;
    }
  }
  return {
    for (final entry in counts.entries)
      if (entry.value >= kPublicMinGroupSize) entry.key: entry.value,
  };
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

String _formatTime(DateTime dt) {
  final local = dt.toLocal();
  final h = local.hour.toString().padLeft(2, '0');
  final m = local.minute.toString().padLeft(2, '0');
  final s = local.second.toString().padLeft(2, '0');
  return '$h:$m:$s';
}
