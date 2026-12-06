import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/cache/offline_mode_banner.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/navigation/app_routes.dart';
import '../../visitor_interactions/presentation/event_checkin_sheet.dart';
import 'events_screen.dart';
import 'public_content_providers.dart';
import 'widgets/public_content_states.dart';

class EventDetailScreen extends ConsumerWidget {
  final String eventId;

  const EventDetailScreen({
    super.key,
    required this.eventId,
  });

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(eventDetailProvider(eventId));
    try {
      await ref.read(eventDetailProvider(eventId).future);
    } catch (_) {}
  }

  void _openCheckInSheet(
    BuildContext context, {
    required String eventId,
    required String eventTitle,
    required bool hasCoordinates,
  }) {
    unawaited(
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => EventCheckinSheet(
          eventId: eventId,
          eventTitle: eventTitle,
          hasEventCoordinates: hasCoordinates,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncDetail = ref.watch(eventDetailProvider(eventId));

    return asyncDetail.when(
      skipLoadingOnRefresh: asyncDetail.hasValue,
      loading: () => const PublicLoadingView(
        message: 'Carregando detalhes do evento...',
      ),
      error: (error, _) => PublicErrorView(
        error: error,
        onRetry: () => ref.invalidate(eventDetailProvider(eventId)),
      ),
      data: (result) {
        final event = result.data;
        final theme = Theme.of(context);
        final dateRange = formatLocalDateRange(event.startsAt, event.endsAt);

        return PublicPageFrame(
          maxWidth: 860,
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
                accentColor: context.customColors.brandAccent,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DsBadge(
                      label: eventTypeLabel(event.eventType),
                      tone: eventTypeTone(event.eventType),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      event.title,
                      style: theme.textTheme.headlineSmall,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.schedule_outlined,
                          size: 20,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Text(
                            dateRange,
                            style: theme.textTheme.titleSmall,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.location_on_outlined,
                          size: 20,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Text(
                            event.locationName,
                            style: theme.textTheme.bodyLarge,
                          ),
                        ),
                      ],
                    ),
                    if (event.latitude != null && event.longitude != null) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        'Coordenadas: ${event.latitude!.toStringAsFixed(4)}, ${event.longitude!.toStringAsFixed(4)}',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                    const SizedBox(height: AppSpacing.lg),
                    Text(
                      event.description,
                      style: theme.textTheme.bodyLarge,
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.sm,
                      children: [
                        DsButton(
                          label: 'Registrar Presença (Check-in)',
                          icon: Icons.qr_code_scanner_outlined,
                          onPressed: () => _openCheckInSheet(
                            context,
                            eventId: event.id,
                            eventTitle: event.title,
                            hasCoordinates: event.latitude != null &&
                                event.longitude != null,
                          ),
                        ),
                        DsButton(
                          label: 'Compartilhar evento',
                          icon: Icons.share_outlined,
                          variant: DsButtonVariant.outlined,
                          onPressed: () {
                            unawaited(
                              sharePublicContent(
                                ref: ref,
                                context: context,
                                contentType: 'event',
                                contentId: event.id,
                                subject: event.title,
                                text:
                                    'Evento DSM FATEC Zona Sul: ${event.title} em $dateRange (${event.locationName}).',
                              ),
                            );
                          },
                        ),
                        DsButton(
                          label: 'Voltar aos eventos',
                          icon: Icons.arrow_back,
                          variant: DsButtonVariant.text,
                          onPressed: () {
                            if (context.canPop()) {
                              context.pop();
                            } else {
                              context.go(AppRoutes.events);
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
