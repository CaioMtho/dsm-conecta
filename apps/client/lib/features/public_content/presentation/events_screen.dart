import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/cache/offline_mode_banner.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/navigation/app_routes.dart';
import 'public_content_providers.dart';
import 'widgets/public_content_states.dart';

String eventTypeLabel(String type) {
  return switch (type) {
    'vestibular' => 'Vestibular',
    'feira' => 'Feira',
    'palestra' => 'Palestra',
    'divulgacao' => 'Divulgação',
    'outro' => 'Outro',
    _ => type,
  };
}

DsBadgeTone eventTypeTone(String type) {
  return switch (type) {
    'vestibular' => DsBadgeTone.primary,
    'feira' => DsBadgeTone.success,
    'palestra' => DsBadgeTone.info,
    'divulgacao' => DsBadgeTone.warning,
    _ => DsBadgeTone.neutral,
  };
}

const List<({String? value, String label})> _eventTypeFilters = [
  (value: null, label: 'Todos'),
  (value: 'vestibular', label: 'Vestibular'),
  (value: 'feira', label: 'Feira'),
  (value: 'palestra', label: 'Palestra'),
  (value: 'divulgacao', label: 'Divulgação'),
  (value: 'outro', label: 'Outro'),
];

class EventsScreen extends ConsumerStatefulWidget {
  const EventsScreen({super.key});

  @override
  ConsumerState<EventsScreen> createState() => _EventsScreenState();
}

class _EventsScreenState extends ConsumerState<EventsScreen> {
  bool _upcomingOnly = false;
  String? _selectedEventType;

  EventsQuery get _query =>
      (upcoming: _upcomingOnly, eventType: _selectedEventType);

  Future<void> _refresh() async {
    ref.invalidate(eventsProvider(_query));
    await ref.read(eventsProvider(_query).future);
  }

  @override
  Widget build(BuildContext context) {
    final asyncEvents = ref.watch(eventsProvider(_query));
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return PublicPageFrame(
      onRefresh: _refresh,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Agenda de Eventos',
            style: theme.textTheme.headlineSmall,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Acompanhe o calendário de vestibular, feiras tecnológicas, palestras e ações de divulgação.',
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              DsChip(
                label: 'Somente futuros',
                icon: Icons.upcoming_outlined,
                selected: _upcomingOnly,
                onSelected: (value) => setState(() => _upcomingOnly = value),
              ),
              for (final filter in _eventTypeFilters)
                DsChip(
                  label: filter.label,
                  selected: _selectedEventType == filter.value,
                  onSelected: (_) =>
                      setState(() => _selectedEventType = filter.value),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          asyncEvents.when(
            loading: () => const PublicLoadingView(
              message: 'Carregando agenda de eventos...',
            ),
            error: (error, _) => PublicErrorView(
              error: error,
              onRetry: () => ref.invalidate(eventsProvider(_query)),
            ),
            data: (result) {
              final events = result.data.items;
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
                  if (events.isEmpty)
                    PublicEmptyView(
                      title: 'Nenhum evento encontrado',
                      message:
                          'Não há eventos disponíveis com os filtros selecionados.',
                      icon: Icons.event_busy_outlined,
                      action: (_upcomingOnly || _selectedEventType != null)
                          ? DsButton(
                              label: 'Limpar filtros',
                              variant: DsButtonVariant.outlined,
                              onPressed: () => setState(() {
                                _upcomingOnly = false;
                                _selectedEventType = null;
                              }),
                            )
                          : null,
                    )
                  else
                    for (final event in events) ...[
                      DsCard.institutional(
                        title: event.title,
                        subtitle: formatLocalDateRange(
                          event.startsAt,
                          event.endsAt,
                        ),
                        leading: const Icon(Icons.event_outlined),
                        onTap: () => unawaited(
                          context.push(AppRoutes.eventDetailPath(event.id)),
                        ),
                        body: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: AppSpacing.xs,
                              runSpacing: AppSpacing.xs,
                              children: [
                                DsBadge(
                                  label: eventTypeLabel(event.eventType),
                                  tone: eventTypeTone(event.eventType),
                                ),
                                DsBadge(
                                  label: event.locationName,
                                  tone: DsBadgeTone.neutral,
                                  icon: Icons.location_on_outlined,
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            Text(
                              event.description,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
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
