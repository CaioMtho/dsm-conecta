import 'package:flutter/material.dart';

import '../../../core/design_system/design_system.dart';
import 'admin_content_models.dart';

typedef QuizSubmitCallback = Future<bool> Function(AdminQuizQuestion question);
typedef ConfirmDowngradeCallback = Future<bool> Function(BuildContext context);

Future<bool> showQuizQuestionFormDialog({
  required BuildContext context,
  required bool isCoordinator,
  required QuizSubmitCallback onSubmit,
  ConfirmDowngradeCallback? confirmDowngrade,
  AdminQuizQuestion? initial,
}) async {
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => QuizQuestionFormDialog(
      isCoordinator: isCoordinator,
      onSubmit: onSubmit,
      confirmDowngrade: confirmDowngrade,
      initial: initial,
    ),
  );
  return result ?? false;
}

class _OptionControllers {
  final String? id;
  final TextEditingController label;
  final TextEditingController frontend;
  final TextEditingController backend;
  final TextEditingController infra;
  final TextEditingController fullstack;

  _OptionControllers({
    this.id,
    String label = '',
    int frontend = 0,
    int backend = 0,
    int infra = 0,
    int fullstack = 0,
  })  : label = TextEditingController(text: label),
        frontend = TextEditingController(text: frontend.toString()),
        backend = TextEditingController(text: backend.toString()),
        infra = TextEditingController(text: infra.toString()),
        fullstack = TextEditingController(text: fullstack.toString());

  void dispose() {
    label.dispose();
    frontend.dispose();
    backend.dispose();
    infra.dispose();
    fullstack.dispose();
  }
}

class QuizQuestionFormDialog extends StatefulWidget {
  final bool isCoordinator;
  final QuizSubmitCallback onSubmit;
  final ConfirmDowngradeCallback? confirmDowngrade;
  final AdminQuizQuestion? initial;

  const QuizQuestionFormDialog({
    super.key,
    required this.isCoordinator,
    required this.onSubmit,
    this.confirmDowngrade,
    this.initial,
  });

  @override
  State<QuizQuestionFormDialog> createState() => _QuizQuestionFormDialogState();
}

class _QuizQuestionFormDialogState extends State<QuizQuestionFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _promptController;
  late final TextEditingController _displayOrderController;
  late final List<_OptionControllers> _options;
  late ContentStatus _status;

  bool _isSaving = false;
  String? _optionsCountError;
  List<String?> _optionWeightSumErrors = const <String?>[];

  bool get _isEditing => widget.initial != null;

  List<ContentStatus> get _availableCreationStatuses => widget.isCoordinator
      ? ContentStatus.values
      : const <ContentStatus>[
          ContentStatus.rascunho,
          ContentStatus.pendenteAprovacao,
        ];

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    _promptController = TextEditingController(text: initial?.prompt ?? '');
    _displayOrderController = TextEditingController(
      text: (initial?.displayOrder ?? 0).toString(),
    );
    _status = initial?.status ?? ContentStatus.rascunho;

    if (initial != null && initial.options.isNotEmpty) {
      _options = initial.options
          .map(
            (opt) => _OptionControllers(
              id: opt.id,
              label: opt.label,
              frontend: opt.weightFrontendMobile,
              backend: opt.weightBackendDados,
              infra: opt.weightInfraIot,
              fullstack: opt.weightFullstack,
            ),
          )
          .toList();
    } else {
      _options = <_OptionControllers>[
        _OptionControllers(),
        _OptionControllers(),
      ];
    }
    _optionWeightSumErrors = List<String?>.filled(_options.length, null);
  }

  @override
  void dispose() {
    _promptController.dispose();
    _displayOrderController.dispose();
    for (final opt in _options) {
      opt.dispose();
    }
    super.dispose();
  }

  void _addOption() {
    setState(() {
      _options.add(_OptionControllers());
      _optionsCountError = null;
      _optionWeightSumErrors = List<String?>.filled(_options.length, null);
    });
  }

  void _removeOption(int index) {
    setState(() {
      final removed = _options.removeAt(index);
      removed.dispose();
      _optionWeightSumErrors = List<String?>.filled(_options.length, null);
      if (_options.length < 2) {
        _optionsCountError =
            'Adicione pelo menos 2 alternativas para a pergunta.';
      }
    });
  }

  String? _validateNonNegativeInt(
    String? raw, {
    bool requiredField = true,
    int? max,
  }) {
    final trimmed = raw?.trim() ?? '';
    if (trimmed.isEmpty) {
      return requiredField ? 'Obrigatório' : null;
    }
    final parsed = int.tryParse(trimmed);
    if (parsed == null || parsed < 0) {
      return 'Informe um inteiro >= 0';
    }
    if (max != null && parsed > max) {
      return 'Valor máximo: $max';
    }
    return null;
  }

  bool _validateOptionsBusinessRules() {
    String? countError;
    if (_options.length < 2) {
      countError = 'Adicione pelo menos 2 alternativas para a pergunta.';
    }

    final weightErrors = List<String?>.filled(_options.length, null);
    var hasWeightSumError = false;
    for (var i = 0; i < _options.length; i++) {
      final opt = _options[i];
      final f = int.tryParse(opt.frontend.text.trim()) ?? -1;
      final b = int.tryParse(opt.backend.text.trim()) ?? -1;
      final inf = int.tryParse(opt.infra.text.trim()) ?? -1;
      final fs = int.tryParse(opt.fullstack.text.trim()) ?? -1;
      if (f >= 0 && b >= 0 && inf >= 0 && fs >= 0 && (f + b + inf + fs) <= 0) {
        weightErrors[i] = 'A soma dos 4 pesos deve ser maior que zero.';
        hasWeightSumError = true;
      }
    }

    setState(() {
      _optionsCountError = countError;
      _optionWeightSumErrors = weightErrors;
    });

    return countError == null && !hasWeightSumError;
  }

  Future<void> _submit() async {
    final formValid = _formKey.currentState?.validate() ?? false;
    final optionsValid = _validateOptionsBusinessRules();
    if (!formValid || !optionsValid) {
      return;
    }

    if (!widget.isCoordinator &&
        widget.initial != null &&
        widget.initial!.status == ContentStatus.publicado) {
      final confirmed = widget.confirmDowngrade != null
          ? await widget.confirmDowngrade!(context)
          : await _fallbackConfirmDowngrade(context);
      if (!confirmed || !mounted) return;
    }

    final builtOptions = <AdminQuizOption>[
      for (var i = 0; i < _options.length; i++)
        AdminQuizOption(
          id: _options[i].id,
          label: _options[i].label.text.trim(),
          displayOrder: i,
          weightFrontendMobile: int.parse(_options[i].frontend.text.trim()),
          weightBackendDados: int.parse(_options[i].backend.text.trim()),
          weightInfraIot: int.parse(_options[i].infra.text.trim()),
          weightFullstack: int.parse(_options[i].fullstack.text.trim()),
        ),
    ];

    final question = AdminQuizQuestion(
      id: widget.initial?.id ?? '',
      status: _status,
      audit: widget.initial?.audit,
      prompt: _promptController.text.trim(),
      displayOrder: int.tryParse(_displayOrderController.text.trim()) ?? 0,
      options: builtOptions,
    );

    setState(() => _isSaving = true);
    final success = await widget.onSubmit(question);
    if (!mounted) return;
    setState(() => _isSaving = false);

    if (success) {
      Navigator.of(context).pop(true);
    }
  }

  Future<bool> _fallbackConfirmDowngrade(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        key: const Key('editor_downgrade_warning_dialog'),
        title: const Text('Alterar item publicado?'),
        content: const Text(
          'Salvar alterações em um item publicado alterará automaticamente '
          'seu status para Pendente de Aprovação até nova aprovação pela coordenação.',
        ),
        actions: [
          DsButton(
            key: const Key('editor_downgrade_cancel_button'),
            label: 'Cancelar',
            variant: DsButtonVariant.text,
            onPressed: () => Navigator.of(dialogContext).pop(false),
          ),
          DsButton(
            key: const Key('editor_downgrade_confirm_button'),
            label: 'Salvar e enviar para aprovação',
            variant: DsButtonVariant.primary,
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680, maxHeight: 760),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  _isEditing
                      ? 'Editar pergunta do Quiz'
                      : 'Nova pergunta do Quiz',
                  style: theme.textTheme.titleLarge,
                ),
                const SizedBox(height: AppSpacing.md),
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_isEditing) ...[
                          Wrap(
                            spacing: AppSpacing.sm,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                'Status atual:',
                                style: theme.textTheme.labelLarge,
                              ),
                              DsBadge(
                                label: _status.label,
                                tone: _status.badgeTone,
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.md),
                        ] else ...[
                          DropdownButtonFormField<ContentStatus>(
                            key: const Key('content_form_status_dropdown'),
                            initialValue: _status,
                            decoration: const InputDecoration(
                              labelText: 'Status inicial',
                            ),
                            items: [
                              for (final s in _availableCreationStatuses)
                                DropdownMenuItem(
                                  value: s,
                                  child: Text(s.label),
                                ),
                            ],
                            onChanged: _isSaving
                                ? null
                                : (value) {
                                    if (value != null) {
                                      setState(() => _status = value);
                                    }
                                  },
                          ),
                          const SizedBox(height: AppSpacing.md),
                        ],
                        DsTextField(
                          key: const Key('quiz_prompt_field'),
                          controller: _promptController,
                          label: 'Enunciado da pergunta',
                          maxLines: 3,
                          enabled: !_isSaving,
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) {
                              return 'Informe o enunciado da pergunta.';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: AppSpacing.md),
                        DsTextField(
                          key: const Key('quiz_display_order_field'),
                          controller: _displayOrderController,
                          label: 'Ordem de exibição',
                          keyboardType: TextInputType.number,
                          enabled: !_isSaving,
                          validator: (value) => _validateNonNegativeInt(value),
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: AppSpacing.sm,
                          runSpacing: AppSpacing.sm,
                          children: [
                            Text(
                              'Alternativas (${_options.length})',
                              style: theme.textTheme.titleMedium,
                            ),
                            DsButton(
                              key: const Key('quiz_add_option_button'),
                              label: 'Adicionar alternativa',
                              icon: Icons.add,
                              variant: DsButtonVariant.outlined,
                              size: DsButtonSize.small,
                              onPressed: _isSaving ? null : _addOption,
                            ),
                          ],
                        ),
                        if (_optionsCountError != null) ...[
                          const SizedBox(height: AppSpacing.sm),
                          Text(
                            _optionsCountError!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.error,
                            ),
                          ),
                        ],
                        const SizedBox(height: AppSpacing.sm),
                        for (var i = 0; i < _options.length; i++) ...[
                          _buildOptionCard(context, i),
                          const SizedBox(height: AppSpacing.md),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: [
                    DsButton(
                      key: const Key('content_form_cancel_button'),
                      label: 'Cancelar',
                      variant: DsButtonVariant.text,
                      onPressed: _isSaving
                          ? null
                          : () => Navigator.of(context).pop(false),
                    ),
                    DsButton(
                      key: const Key('content_form_save_button'),
                      label: 'Salvar',
                      variant: DsButtonVariant.primary,
                      isLoading: _isSaving,
                      onPressed: _isSaving ? null : _submit,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOptionCard(BuildContext context, int index) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final opt = _options[index];
    final weightError = index < _optionWeightSumErrors.length
        ? _optionWeightSumErrors[index]
        : null;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: AppRadius.borderMd,
        border: Border.all(
          color: weightError != null
              ? colorScheme.error
              : colorScheme.outlineVariant,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              Text(
                'Alternativa ${index + 1}',
                style: theme.textTheme.labelLarge,
              ),
              DsButton(
                key: Key('quiz_remove_option_button_$index'),
                label: 'Remover',
                icon: Icons.delete_outline,
                variant: DsButtonVariant.text,
                size: DsButtonSize.small,
                isDestructive: true,
                onPressed: _isSaving ? null : () => _removeOption(index),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          DsTextField(
            key: Key('quiz_option_label_$index'),
            controller: opt.label,
            label: 'Texto da alternativa',
            enabled: !_isSaving,
            validator: (value) {
              if (value == null || value.trim().isEmpty) {
                return 'Informe o texto da alternativa.';
              }
              return null;
            },
          ),
          const SizedBox(height: AppSpacing.md),
          LayoutBuilder(
            builder: (context, constraints) {
              final twoCols = constraints.maxWidth >= 440;
              final fieldWidth = twoCols
                  ? (constraints.maxWidth - AppSpacing.sm) / 2
                  : constraints.maxWidth;
              return Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  SizedBox(
                    width: fieldWidth,
                    child: DsTextField(
                      key: Key('quiz_option_weight_frontend_$index'),
                      controller: opt.frontend,
                      label: 'Peso Frontend / Mobile',
                      keyboardType: TextInputType.number,
                      enabled: !_isSaving,
                      validator: (v) => _validateNonNegativeInt(v, max: 32767),
                    ),
                  ),
                  SizedBox(
                    width: fieldWidth,
                    child: DsTextField(
                      key: Key('quiz_option_weight_backend_$index'),
                      controller: opt.backend,
                      label: 'Peso Backend / Dados',
                      keyboardType: TextInputType.number,
                      enabled: !_isSaving,
                      validator: (v) => _validateNonNegativeInt(v, max: 32767),
                    ),
                  ),
                  SizedBox(
                    width: fieldWidth,
                    child: DsTextField(
                      key: Key('quiz_option_weight_infra_$index'),
                      controller: opt.infra,
                      label: 'Peso Infra / IoT',
                      keyboardType: TextInputType.number,
                      enabled: !_isSaving,
                      validator: (v) => _validateNonNegativeInt(v, max: 32767),
                    ),
                  ),
                  SizedBox(
                    width: fieldWidth,
                    child: DsTextField(
                      key: Key('quiz_option_weight_fullstack_$index'),
                      controller: opt.fullstack,
                      label: 'Peso Fullstack',
                      keyboardType: TextInputType.number,
                      enabled: !_isSaving,
                      validator: (v) => _validateNonNegativeInt(v, max: 32767),
                    ),
                  ),
                ],
              );
            },
          ),
          if (weightError != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              weightError,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.error,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
