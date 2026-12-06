import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design_system/design_system.dart';

class DesignSystemGalleryScreen extends ConsumerStatefulWidget {
  static const Key themeToggleKey = Key('ds_gallery_theme_toggle');

  const DesignSystemGalleryScreen({super.key});

  @override
  ConsumerState<DesignSystemGalleryScreen> createState() =>
      _DesignSystemGalleryScreenState();
}

class _DesignSystemGalleryScreenState
    extends ConsumerState<DesignSystemGalleryScreen> {
  final _textController = TextEditingController(text: 'DSM Conecta');
  final Set<String> _selectedFilters = {'Flutter'};

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  String _hex(Color color) {
    final rgb = color.toARGB32() & 0x00FFFFFF;
    return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final customColors = context.customColors;
    final isDark = theme.brightness == Brightness.dark;

    final colorSwatches = <(String, Color, Color)>[
      ('Primary', colorScheme.primary, colorScheme.onPrimary),
      (
        'Primary Container',
        colorScheme.primaryContainer,
        colorScheme.onPrimaryContainer,
      ),
      ('Secondary', colorScheme.secondary, colorScheme.onSecondary),
      ('Tertiary', colorScheme.tertiary, colorScheme.onTertiary),
      ('Surface', colorScheme.surface, colorScheme.onSurface),
      (
        'Surface Container',
        colorScheme.surfaceContainer,
        colorScheme.onSurface,
      ),
      ('Error', colorScheme.error, colorScheme.onError),
      ('Success', customColors.success, customColors.onSuccess),
      ('Warning', customColors.warning, customColors.onWarning),
      ('Info', customColors.info, customColors.onInfo),
      ('Neutral', customColors.neutral, customColors.onNeutral),
      ('Brand Accent', customColors.brandAccent, colorScheme.onPrimary),
      ('Focus Ring', customColors.focusRing, colorScheme.onTertiary),
    ];

    return Scaffold(
      appBar: DsAppBar(
        title: 'Design System DSM Conecta',
        subtitle: 'Identidade Institucional CPS / FATEC',
        actions: [
          IconButton(
            key: DesignSystemGalleryScreen.themeToggleKey,
            tooltip: isDark ? 'Alternar para tema claro' : 'Alternar para tema escuro',
            icon: Icon(isDark ? Icons.light_mode : Icons.dark_mode),
            onPressed: () {
              ref
                  .read(themeModeProvider.notifier)
                  .setThemeMode(isDark ? ThemeMode.light : ThemeMode.dark);
            },
          ),
        ],
      ),
      body: ListView(
        padding: AppSpacing.pagePadding,
        children: [
          const _SectionHeader(
            title: 'Paleta de Cores',
            subtitle: 'Contraste verificado WCAG 2.1 AA nos modos Claro e Escuro.',
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final (name, bg, fg) in colorSwatches)
                _ColorSwatchTile(
                  name: name,
                  hex: _hex(bg),
                  background: bg,
                  foreground: fg,
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          const _SectionHeader(
            title: 'Tipografia',
            subtitle: 'Fonte nativa do sistema com suporte total a TextScaler.',
          ),
          const SizedBox(height: AppSpacing.sm),
          DsCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Display Small', style: theme.textTheme.displaySmall),
                const SizedBox(height: AppSpacing.xs),
                Text('Headline Medium', style: theme.textTheme.headlineMedium),
                const SizedBox(height: AppSpacing.xs),
                Text('Title Large', style: theme.textTheme.titleLarge),
                const SizedBox(height: AppSpacing.xs),
                Text('Title Medium', style: theme.textTheme.titleMedium),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Body Large — Curso de Desenvolvimento de Software Multiplataforma.',
                  style: theme.textTheme.bodyLarge,
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Body Medium — Texto corrido institucional com contraste AA.',
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: AppSpacing.xs),
                Text('Label Medium', style: theme.textTheme.labelMedium),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          const _SectionHeader(
            title: 'Botões',
            subtitle: 'Variantes e estados interativos (hover, foco por teclado, loading e desabilitado).',
          ),
          const SizedBox(height: AppSpacing.sm),
          DsCard(
            child: Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                DsButton(
                  label: 'Primário',
                  icon: Icons.rocket_launch,
                  variant: DsButtonVariant.primary,
                  onPressed: () {},
                ),
                DsButton(
                  label: 'Secundário',
                  icon: Icons.layers,
                  variant: DsButtonVariant.secondary,
                  onPressed: () {},
                ),
                DsButton(
                  label: 'Contorno',
                  icon: Icons.open_in_new,
                  variant: DsButtonVariant.outlined,
                  onPressed: () {},
                ),
                DsButton(
                  label: 'Texto',
                  variant: DsButtonVariant.text,
                  onPressed: () {},
                ),
                DsButton(
                  label: 'Carregando',
                  isLoading: true,
                  onPressed: () {},
                ),
                const DsButton(
                  label: 'Desabilitado',
                  onPressed: null,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          const _SectionHeader(
            title: 'Cards',
            subtitle: 'Apresentação institucional, disciplinas da matriz e vitrine de projetos.',
          ),
          const SizedBox(height: AppSpacing.sm),
          DsCard.institutional(
            title: 'Sobre o Curso DSM',
            subtitle: 'FATEC Zona Sul • 6 semestres',
            leading: const Icon(Icons.school),
            body: Text(
              'Formação tecnológica voltada ao desenvolvimento Web, Mobile e Desktop com boas práticas de engenharia.',
              style: theme.textTheme.bodyMedium,
            ),
            onTap: () {},
          ),
          const SizedBox(height: AppSpacing.md),
          DsCard.subject(
            code: 'DSM-301',
            title: 'Técnicas de Programação II',
            semesterLabel: '3º Semestre',
            workloadLabel: '80h',
            description: 'Arquitetura limpa, testes automatizados e padrões de projeto.',
            onTap: () {},
          ),
          const SizedBox(height: AppSpacing.md),
          DsCard.project(
            title: 'DSM Conecta',
            semesterLabel: '2026/2',
            summary: 'Aplicativo multiplataforma de divulgação institucional com telemetria MQTT.',
            technologies: const ['Flutter', 'FastAPI', 'TimescaleDB', 'MQTT'],
            onTap: () {},
          ),
          const SizedBox(height: AppSpacing.lg),
          const _SectionHeader(
            title: 'Campos de Texto',
            subtitle: 'Estados padrão, preenchido, erro e desabilitado.',
          ),
          const SizedBox(height: AppSpacing.sm),
          DsCard(
            child: Column(
              children: [
                DsTextField(
                  controller: _textController,
                  label: 'Nome do visitante',
                  helperText: 'Campo com estado de foco e hover padronizados.',
                  prefixIcon: const Icon(Icons.person_outline),
                ),
                const SizedBox(height: AppSpacing.md),
                const DsTextField(
                  label: 'E-mail',
                  hintText: 'nome@fatec.sp.gov.br',
                  errorText: 'Informe um endereço de e-mail válido.',
                  prefixIcon: Icon(Icons.mail_outline),
                ),
                const SizedBox(height: AppSpacing.md),
                const DsTextField(
                  label: 'Campo desabilitado',
                  hintText: 'Indisponível para edição',
                  enabled: false,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          const _SectionHeader(
            title: 'Badges e Chips',
            subtitle: 'Indicadores semânticos e filtros interativos de tecnologias.',
          ),
          const SizedBox(height: AppSpacing.sm),
          DsCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: [
                    DsBadge(label: 'CPS / FATEC', tone: DsBadgeTone.primary),
                    DsBadge(
                      label: 'Online',
                      tone: DsBadgeTone.success,
                      icon: Icons.check_circle,
                    ),
                    DsBadge(
                      label: 'Atenção',
                      tone: DsBadgeTone.warning,
                      icon: Icons.warning_amber,
                    ),
                    DsBadge(label: 'Informação', tone: DsBadgeTone.info),
                    DsBadge(label: 'Erro', tone: DsBadgeTone.error),
                    DsBadge(label: 'Neutro', tone: DsBadgeTone.neutral),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: [
                    for (final tech in ['Flutter', 'Python', 'Docker', 'IoT'])
                      DsChip(
                        label: tech,
                        selected: _selectedFilters.contains(tech),
                        onSelected: (isSelected) {
                          setState(() {
                            if (isSelected) {
                              _selectedFilters.add(tech);
                            } else {
                              _selectedFilters.remove(tech);
                            }
                          });
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final String subtitle;

  const _SectionHeader({required this.title, required this.subtitle});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: theme.textTheme.titleLarge),
        const SizedBox(height: AppSpacing.xs),
        Text(subtitle, style: theme.textTheme.bodySmall),
      ],
    );
  }
}

class _ColorSwatchTile extends StatelessWidget {
  final String name;
  final String hex;
  final Color background;
  final Color foreground;

  const _ColorSwatchTile({
    required this.name,
    required this.hex,
    required this.background,
    required this.foreground,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      constraints: const BoxConstraints(minWidth: 132),
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: background,
        borderRadius: AppRadius.borderSm,
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            name,
            style: theme.textTheme.labelMedium?.copyWith(color: foreground),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            hex,
            style: theme.textTheme.labelSmall?.copyWith(color: foreground),
          ),
        ],
      ),
    );
  }
}
