import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design_system/design_system.dart';
import '../../public_content/presentation/widgets/public_content_states.dart';
import '../data/visitor_interaction_models.dart';
import '../data/visitor_interactions_repository.dart';

class _TimelineEntry {
  final DateTime timestamp;
  final IconData icon;
  final String title;
  final String subtitle;

  const _TimelineEntry({
    required this.timestamp,
    required this.icon,
    required this.title,
    required this.subtitle,
  });
}

class SessionHistorySection extends ConsumerWidget {
  final String? sessionId;

  const SessionHistorySection({
    super.key,
    required this.sessionId,
  });

  String _telemetryCategoryLabel(String category) {
    return switch (category) {
      'interacao_tela' => 'Interação de tela',
      'leitura_sensor' => 'Leitura de sensor',
      'questionario_vocacional' => 'Questionário vocacional',
      'presenca_evento' => 'Presença em evento',
      'contagem_estande' => 'Contagem de estande',
      _ => category,
    };
  }

  List<_TimelineEntry> _buildTimeline(SessionHistory history) {
    final entries = <_TimelineEntry>[
      for (final checkin in history.eventCheckins)
        _TimelineEntry(
          timestamp: checkin.checkedInAt,
          icon: Icons.how_to_reg_outlined,
          title: 'Check-in: ${checkin.eventTitle}',
          subtitle: checkin.method == 'geolocation'
              ? 'Registrado por geolocalização'
              : 'Registrado por QR Code',
        ),
      for (final quiz in history.quizSubmissions)
        _TimelineEntry(
          timestamp: quiz.submittedAt,
          icon: Icons.quiz_outlined,
          title:
              'Quiz Vocacional: ${quizProfileDisplayLabel(quiz.dominantProfile)}',
          subtitle: 'Resultado orientativo registrado',
        ),
      for (final telemetry in history.telemetryEvents)
        _TimelineEntry(
          timestamp: telemetry.timestamp,
          icon: Icons.analytics_outlined,
          title: _telemetryCategoryLabel(telemetry.category),
          subtitle: 'Origem: ${telemetry.source}',
        ),
    ];

    entries.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return entries.take(15).toList(growable: false);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final activeSessionId = sessionId;

    if (activeSessionId == null || activeSessionId.isEmpty) {
      return DsCard.institutional(
        title: 'Histórico da Minha Sessão',
        leading: const Icon(Icons.history),
        body: Text(
          'Nenhuma sessão ativa no momento. Quando o consentimento de telemetria estiver ativo, suas interações aparecerão aqui.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }

    final asyncHistory = ref.watch(sessionHistoryProvider(activeSessionId));

    return DsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.history, color: colorScheme.primary),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  'Histórico da Minha Sessão',
                  style: theme.textTheme.titleMedium,
                ),
              ),
              IconButton(
                tooltip: 'Atualizar histórico',
                icon: const Icon(Icons.refresh),
                onPressed: () =>
                    ref.invalidate(sessionHistoryProvider(activeSessionId)),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          asyncHistory.when(
            skipLoadingOnRefresh: asyncHistory.hasValue,
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
              child: Center(
                child: CircularProgressIndicator(
                  semanticsLabel: 'Carregando histórico da sessão',
                ),
              ),
            ),
            error: (error, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  friendlyPublicErrorMessage(error),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                DsButton(
                  label: 'Tentar novamente',
                  icon: Icons.refresh,
                  variant: DsButtonVariant.outlined,
                  size: DsButtonSize.small,
                  onPressed: () =>
                      ref.invalidate(sessionHistoryProvider(activeSessionId)),
                ),
              ],
            ),
            data: (history) {
              final timeline = _buildTimeline(history);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: [
                      DsBadge(
                        label: 'Telemetria: ${history.telemetryEvents.length}',
                        tone: DsBadgeTone.info,
                      ),
                      DsBadge(
                        label: 'Check-ins: ${history.eventCheckins.length}',
                        tone: DsBadgeTone.success,
                      ),
                      DsBadge(
                        label: 'Quizzes: ${history.quizSubmissions.length}',
                        tone: DsBadgeTone.primary,
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  if (timeline.isEmpty)
                    Text(
                      'Nenhuma interação registrada no servidor para esta sessão ainda.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    )
                  else
                    for (final item in timeline)
                      Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              item.icon,
                              size: 18,
                              color: colorScheme.primary,
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.title,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    '${item.subtitle} • ${formatLocalDateTime(item.timestamp)}',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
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
