import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design_system/design_system.dart';
import '../../core/network/api/api_exceptions.dart';
import '../../core/privacy/consent_state.dart';
import '../../core/privacy/privacy_notifier.dart';
import '../../core/session/session_notifier.dart';
import '../../core/telemetry/buffer/telemetry_buffer_service.dart';
import '../visitor_interactions/data/visitor_interactions_repository.dart';
import '../visitor_interactions/presentation/session_history_section.dart';

enum _OfflineDeleteChoice { retry, localOnly, cancel }

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _isDeleting = false;

  Future<void> _clearBufferSafely(TelemetryBufferService bufferService) async {
    try {
      await bufferService.clear();
    } catch (_) {
      // Hive box may not be opened in lightweight environments.
    }
  }

  Future<void> _handleCoordinatedDeletion(String? sessionId) async {
    if (_isDeleting) return;

    final repo = ref.read(visitorInteractionsRepositoryProvider);
    final bufferService = ref.read(telemetryBufferServiceProvider);
    final privacyNotifier = ref.read(privacyNotifierProvider.notifier);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: const Text('Excluir Dados e Sessão (RF12)'),
        content: const Text(
          'Esta ação removerá permanentemente os dados vinculados à sua sessão no servidor (eventos de telemetria, quizzes e check-ins) e limpará todos os dados locais de privacidade e o buffer offline. Deseja continuar?',
        ),
        actions: [
          DsButton(
            label: 'Cancelar',
            variant: DsButtonVariant.text,
            onPressed: () => Navigator.of(dialogContext).pop(false),
          ),
          DsButton(
            key: const Key('btn_confirm_delete_all_data'),
            label: 'Confirmar Exclusão',
            isDestructive: true,
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _isDeleting = true);

    try {
      if (sessionId == null || sessionId.isEmpty) {
        await _clearBufferSafely(bufferService);
        await privacyNotifier.clearAllData();
        if (mounted) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              const SnackBar(
                content: Text('Dados locais e sessão excluídos.'),
              ),
            );
        }
        return;
      }

      // Clear queued events first so TelemetrySyncWorker cannot re-upload old events after DELETE.
      await _clearBufferSafely(bufferService);

      var shouldTryRemote = true;
      while (shouldTryRemote) {
        shouldTryRemote = false;
        try {
          await repo.deleteSession(sessionId);
          await _clearBufferSafely(bufferService);
          await privacyNotifier.clearAllData();
          if (mounted) {
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(
                const SnackBar(
                  content: Text(
                    'Dados remotos e locais da sessão excluídos com sucesso.',
                  ),
                ),
              );
          }
        } on NetworkOfflineException {
          if (!mounted) return;
          final choice = await showDialog<_OfflineDeleteChoice>(
            context: context,
            builder: (dialogContext) => AlertDialog(
              scrollable: true,
              title: const Text('Dispositivo sem conexão'),
              content: const Text(
                'Não foi possível excluir os dados no servidor porque você está sem conexão com a internet. Você pode tentar novamente quando estiver online ou limpar apenas os dados locais agora.',
              ),
              actions: [
                DsButton(
                  label: 'Cancelar',
                  variant: DsButtonVariant.text,
                  onPressed: () => Navigator.of(dialogContext)
                      .pop(_OfflineDeleteChoice.cancel),
                ),
                DsButton(
                  key: const Key('btn_delete_local_only'),
                  label: 'Limpar apenas dados locais',
                  variant: DsButtonVariant.outlined,
                  isDestructive: true,
                  onPressed: () => Navigator.of(dialogContext)
                      .pop(_OfflineDeleteChoice.localOnly),
                ),
                DsButton(
                  label: 'Tentar novamente',
                  onPressed: () => Navigator.of(dialogContext)
                      .pop(_OfflineDeleteChoice.retry),
                ),
              ],
            ),
          );

          if (choice == _OfflineDeleteChoice.retry) {
            shouldTryRemote = true;
          } else if (choice == _OfflineDeleteChoice.localOnly) {
            await _clearBufferSafely(bufferService);
            await privacyNotifier.clearAllData();
            if (mounted) {
              ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Dados locais excluídos. Conecte-se para concluir a exclusão remota se necessário.',
                    ),
                  ),
                );
            }
          }
        } catch (error) {
          if (!mounted) return;
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                content: Text(
                  error is ApiException
                      ? error.message
                      : 'Não foi possível excluir os dados no servidor agora. Tente novamente.',
                ),
              ),
            );
        }
      }
    } finally {
      if (mounted) {
        setState(() => _isDeleting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final customColors = context.customColors;
    final consent = ref.watch(privacyNotifierProvider);
    final sessionId = ref.watch(sessionNotifierProvider);
    final themeMode = ref.watch(themeModeProvider);

    return Scaffold(
      appBar: const DsAppBar(title: 'Configurações de Privacidade'),
      body: SingleChildScrollView(
        padding: AppSpacing.pagePadding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DsCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.fingerprint, color: colorScheme.primary),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          'Sessão Anônima',
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  if (sessionId != null)
                    ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: SelectableText(
                          sessionId,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurface,
                          ),
                        ),
                      ),
                    )
                  else
                    Text(
                      'Nenhuma sessão ativa (consentimento inativo)',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  const SizedBox(height: AppSpacing.sm + AppSpacing.xs),
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: [
                      if (sessionId != null)
                        DsButton(
                          key: const Key('btn_copy_session'),
                          label: 'Copiar',
                          icon: Icons.copy,
                          variant: DsButtonVariant.outlined,
                          size: DsButtonSize.small,
                          onPressed: () {
                            unawaited(
                              Clipboard.setData(ClipboardData(text: sessionId)),
                            );
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('ID de sessão copiado!'),
                              ),
                            );
                          },
                        ),
                      if (consent.status == ConsentStatus.accepted &&
                          consent.telemetryAccepted)
                        DsButton(
                          key: const Key('btn_regenerate_session'),
                          label: 'Gerar Nova Sessão',
                          icon: Icons.refresh,
                          variant: DsButtonVariant.outlined,
                          size: DsButtonSize.small,
                          onPressed: () {
                            ref
                                .read(sessionNotifierProvider.notifier)
                                .regenerateSession();
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Nova sessão gerada.'),
                              ),
                            );
                          },
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            DsCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.contrast, color: colorScheme.primary),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          'Aparência',
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final scaledBody =
                          MediaQuery.textScalerOf(context).scale(14);
                      final useCompactChips =
                          constraints.maxWidth < 320 || scaledBody > 18;
                      if (useCompactChips) {
                        return Wrap(
                          key: const Key('theme_mode_selector'),
                          spacing: AppSpacing.sm,
                          runSpacing: AppSpacing.sm,
                          children: [
                            DsChip(
                              label: 'Sistema',
                              icon: Icons.settings_brightness,
                              selected: themeMode == ThemeMode.system,
                              onSelected: (_) => unawaited(
                                ref
                                    .read(themeModeProvider.notifier)
                                    .setThemeMode(ThemeMode.system),
                              ),
                            ),
                            DsChip(
                              label: 'Claro',
                              icon: Icons.light_mode,
                              selected: themeMode == ThemeMode.light,
                              onSelected: (_) => unawaited(
                                ref
                                    .read(themeModeProvider.notifier)
                                    .setThemeMode(ThemeMode.light),
                              ),
                            ),
                            DsChip(
                              label: 'Escuro',
                              icon: Icons.dark_mode,
                              selected: themeMode == ThemeMode.dark,
                              onSelected: (_) => unawaited(
                                ref
                                    .read(themeModeProvider.notifier)
                                    .setThemeMode(ThemeMode.dark),
                              ),
                            ),
                          ],
                        );
                      }
                      return SegmentedButton<ThemeMode>(
                        key: const Key('theme_mode_selector'),
                        segments: const [
                          ButtonSegment<ThemeMode>(
                            value: ThemeMode.system,
                            label: Text('Sistema'),
                            icon: Icon(Icons.settings_brightness),
                          ),
                          ButtonSegment<ThemeMode>(
                            value: ThemeMode.light,
                            label: Text('Claro'),
                            icon: Icon(Icons.light_mode),
                          ),
                          ButtonSegment<ThemeMode>(
                            value: ThemeMode.dark,
                            label: Text('Escuro'),
                            icon: Icon(Icons.dark_mode),
                          ),
                        ],
                        selected: {themeMode},
                        onSelectionChanged: (selection) {
                          unawaited(
                            ref
                                .read(themeModeProvider.notifier)
                                .setThemeMode(selection.first),
                          );
                        },
                      );
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            DsCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  ListTile(
                    title: Text(
                      'Status de Consentimento',
                      style: theme.textTheme.titleSmall,
                    ),
                    subtitle: Text(
                      consent.status == ConsentStatus.accepted
                          ? 'Ativo (aceite registrado)'
                          : consent.status == ConsentStatus.rejected
                              ? 'Recusado/Revogado'
                              : 'Pendente de resposta',
                    ),
                    trailing: DsBadge(
                      label: consent.status == ConsentStatus.accepted
                          ? 'Ativo'
                          : consent.status == ConsentStatus.rejected
                              ? 'Revogado'
                              : 'Pendente',
                      tone: consent.status == ConsentStatus.accepted
                          ? DsBadgeTone.success
                          : consent.status == ConsentStatus.rejected
                              ? DsBadgeTone.error
                              : DsBadgeTone.warning,
                      icon: consent.status == ConsentStatus.accepted
                          ? Icons.check_circle
                          : Icons.cancel,
                    ),
                  ),
                  SwitchListTile(
                    title: const Text('Telemetria de Uso'),
                    subtitle: const Text('Envio de métricas de navegação.'),
                    value: consent.telemetryAccepted,
                    onChanged: (val) {
                      unawaited(
                        ref.read(privacyNotifierProvider.notifier).acceptCustom(
                              telemetry: val,
                              sensors: consent.sensorsAccepted,
                            ),
                      );
                    },
                  ),
                  SwitchListTile(
                    title: const Text('Sensores do Dispositivo'),
                    subtitle: const Text('Coleta de acelerômetro e movimento.'),
                    value: consent.sensorsAccepted,
                    onChanged: (val) {
                      unawaited(
                        ref.read(privacyNotifierProvider.notifier).acceptCustom(
                              telemetry: consent.telemetryAccepted,
                              sensors: val,
                            ),
                      );
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            SessionHistorySection(sessionId: sessionId),
            const SizedBox(height: AppSpacing.lg),
            ListTile(
              key: const Key('btn_revoke_consent'),
              leading: Icon(Icons.block, color: customColors.warning),
              title: const Text('Revogar Consentimento'),
              subtitle: const Text(
                'Interrompe qualquer coleta e descarta a sessão atual.',
              ),
              onTap: () async {
                await ref.read(privacyNotifierProvider.notifier).revoke();
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Consentimento revogado com sucesso.'),
                    ),
                  );
                }
              },
            ),
            const Divider(),
            ListTile(
              key: const Key('btn_delete_all_data'),
              enabled: !_isDeleting,
              leading: Icon(Icons.delete_forever, color: colorScheme.error),
              title: const Text('Excluir Dados e Sessão (RF12)'),
              subtitle: const Text(
                'Remove dados da sessão no servidor, preferências de privacidade e buffer offline.',
              ),
              onTap: _isDeleting
                  ? null
                  : () => unawaited(_handleCoordinatedDeletion(sessionId)),
            ),
          ],
        ),
      ),
    );
  }
}
