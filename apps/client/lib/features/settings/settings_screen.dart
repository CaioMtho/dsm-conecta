import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design_system/design_system.dart';
import '../../core/privacy/consent_state.dart';
import '../../core/privacy/privacy_notifier.dart';
import '../../core/session/session_notifier.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
                SelectableText(
                  sessionId ?? 'Nenhuma sessão ativa (consentimento inativo)',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: sessionId != null
                        ? colorScheme.onSurface
                        : colorScheme.onSurfaceVariant,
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
                          Clipboard.setData(ClipboardData(text: sessionId));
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
                    final scaledBody = MediaQuery.textScalerOf(context).scale(14);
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
                            onSelected: (_) => ref
                                .read(themeModeProvider.notifier)
                                .setThemeMode(ThemeMode.system),
                          ),
                          DsChip(
                            label: 'Claro',
                            icon: Icons.light_mode,
                            selected: themeMode == ThemeMode.light,
                            onSelected: (_) => ref
                                .read(themeModeProvider.notifier)
                                .setThemeMode(ThemeMode.light),
                          ),
                          DsChip(
                            label: 'Escuro',
                            icon: Icons.dark_mode,
                            selected: themeMode == ThemeMode.dark,
                            onSelected: (_) => ref
                                .read(themeModeProvider.notifier)
                                .setThemeMode(ThemeMode.dark),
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
                        ref
                            .read(themeModeProvider.notifier)
                            .setThemeMode(selection.first);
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
                    ref.read(privacyNotifierProvider.notifier).acceptCustom(
                          telemetry: val,
                          sensors: consent.sensorsAccepted,
                        );
                  },
                ),
                SwitchListTile(
                  title: const Text('Sensores do Dispositivo'),
                  subtitle: const Text('Coleta de acelerômetro e movimento.'),
                  value: consent.sensorsAccepted,
                  onChanged: (val) {
                    ref.read(privacyNotifierProvider.notifier).acceptCustom(
                          telemetry: consent.telemetryAccepted,
                          sensors: val,
                        );
                  },
                ),
              ],
            ),
          ),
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
            leading: Icon(Icons.delete_forever, color: colorScheme.error),
            title: const Text('Excluir Dados Locais e Sessão (RF12)'),
            subtitle: const Text(
              'Remove todas as preferências de privacidade e limpa a sessão ativa.',
            ),
            onTap: () async {
              await ref.read(privacyNotifierProvider.notifier).clearAllData();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Dados locais e sessão excluídos.'),
                  ),
                );
              }
            },
          ),
          ],
        ),
      ),
    );
  }
}
