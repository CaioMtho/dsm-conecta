import 'package:flutter/material.dart';

import '../../../core/design_system/design_system.dart';
import 'admin_content_models.dart';
import 'quiz_question_form.dart';

typedef ContentSubmitCallback = Future<bool> Function(Object item);

Future<bool> confirmEditorPublishedDowngrade(BuildContext context) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      key: const Key('editor_downgrade_warning_dialog'),
      title: const Text('Alterar item publicado?'),
      content: const Text(
        'Ao salvar alterações em um item já publicado, o status será '
        'automaticamente alterado para Pendente de Aprovação até nova '
        'aprovação pela coordenação.',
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

Future<bool> showAdminContentFormDialog({
  required BuildContext context,
  required AdminContentResource resource,
  required bool isCoordinator,
  required ContentSubmitCallback onSubmit,
  Object? initialItem,
}) async {
  if (resource == AdminContentResource.quizQuestions) {
    return showQuizQuestionFormDialog(
      context: context,
      isCoordinator: isCoordinator,
      initial: initialItem as AdminQuizQuestion?,
      confirmDowngrade: confirmEditorPublishedDowngrade,
      onSubmit: (question) => onSubmit(question),
    );
  }

  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => _AdminContentFormDialog(
      resource: resource,
      isCoordinator: isCoordinator,
      initialItem: initialItem,
      onSubmit: onSubmit,
    ),
  );
  return result ?? false;
}

class _AdminContentFormDialog extends StatefulWidget {
  final AdminContentResource resource;
  final bool isCoordinator;
  final Object? initialItem;
  final ContentSubmitCallback onSubmit;

  const _AdminContentFormDialog({
    required this.resource,
    required this.isCoordinator,
    required this.initialItem,
    required this.onSubmit,
  });

  @override
  State<_AdminContentFormDialog> createState() =>
      _AdminContentFormDialogState();
}

class _AdminContentFormDialogState extends State<_AdminContentFormDialog> {
  final _formKey = GlobalKey<FormState>();
  final Map<String, TextEditingController> _controllers =
      <String, TextEditingController>{};

  late ContentStatus _status;
  late TestimonialAuthorRole _authorRole;
  late AdminEventType _eventType;
  bool _isSaving = false;

  bool get _isEditing => widget.initialItem != null;

  List<ContentStatus> get _availableCreationStatuses => widget.isCoordinator
      ? ContentStatus.values
      : const <ContentStatus>[
          ContentStatus.rascunho,
          ContentStatus.pendenteAprovacao,
        ];

  TextEditingController _ctrl(String key, [String initialText = '']) {
    return _controllers.putIfAbsent(
      key,
      () => TextEditingController(text: initialText),
    );
  }

  @override
  void initState() {
    super.initState();
    _initFields();
  }

  void _initFields() {
    final initial = widget.initialItem;
    _authorRole = TestimonialAuthorRole.estudante;
    _eventType = AdminEventType.divulgacao;

    switch (widget.resource) {
      case AdminContentResource.course:
        final item = initial as AdminCourseInfo?;
        _status = item?.status ?? ContentStatus.rascunho;
        _ctrl('slug', item?.slug ?? '');
        _ctrl('title', item?.title ?? '');
        _ctrl('summary', item?.summary ?? '');
        _ctrl('graduate_profile', item?.graduateProfile ?? '');
        _ctrl('duration_semesters', (item?.durationSemesters ?? 6).toString());
        _ctrl('shifts', _formatCsv(item?.shifts ?? const <String>[]));
        _ctrl(
          'admission_forms',
          _formatCsv(item?.admissionForms ?? const <String>[]),
        );
      case AdminContentResource.curriculum:
        final item = initial as AdminCurriculumSubject?;
        _status = item?.status ?? ContentStatus.rascunho;
        _ctrl('code', item?.code ?? '');
        _ctrl('name', item?.name ?? '');
        _ctrl('semester', (item?.semester ?? 1).toString());
        _ctrl('workload_hours', (item?.workloadHours ?? 80).toString());
        _ctrl('description', item?.description ?? '');
      case AdminContentResource.projects:
        final item = initial as AdminProject?;
        _status = item?.status ?? ContentStatus.rascunho;
        _ctrl('title', item?.title ?? '');
        _ctrl('summary', item?.summary ?? '');
        _ctrl('description', item?.description ?? '');
        _ctrl('semester_label', item?.semesterLabel ?? '');
        _ctrl(
          'technologies',
          _formatCsv(item?.technologies ?? const <String>[]),
        );
        _ctrl('authors', _formatCsv(item?.authors ?? const <String>[]));
        _ctrl('image_url', item?.imageUrl ?? '');
        _ctrl('repository_url', item?.repositoryUrl ?? '');
      case AdminContentResource.testimonials:
        final item = initial as AdminTestimonial?;
        _status = item?.status ?? ContentStatus.rascunho;
        _authorRole = item?.authorRole ?? TestimonialAuthorRole.estudante;
        _ctrl('author_name', item?.authorName ?? '');
        _ctrl(
          'graduation_year',
          item?.graduationYear != null ? item!.graduationYear.toString() : '',
        );
        _ctrl('quote', item?.quote ?? '');
        _ctrl('photo_url', item?.photoUrl ?? '');
      case AdminContentResource.events:
        final item = initial as AdminEvent?;
        _status = item?.status ?? ContentStatus.rascunho;
        _eventType = item?.eventType ?? AdminEventType.divulgacao;
        _ctrl('title', item?.title ?? '');
        _ctrl('description', item?.description ?? '');
        _ctrl('location_name', item?.locationName ?? '');
        _ctrl(
          'starts_at',
          item != null ? item.startsAt.toUtc().toIso8601String() : '',
        );
        _ctrl(
          'ends_at',
          item != null ? item.endsAt.toUtc().toIso8601String() : '',
        );
        _ctrl('latitude', item?.latitude?.toString() ?? '');
        _ctrl('longitude', item?.longitude?.toString() ?? '');
        _ctrl('qr_token', item?.qrToken ?? '');
      case AdminContentResource.faqs:
        final item = initial as AdminFaq?;
        _status = item?.status ?? ContentStatus.rascunho;
        _ctrl('question', item?.question ?? '');
        _ctrl('answer', item?.answer ?? '');
        _ctrl('display_order', (item?.displayOrder ?? 0).toString());
      case AdminContentResource.quizQuestions:
        _status = ContentStatus.rascunho;
    }
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  ContentStatus? _extractInitialStatus() {
    final initial = widget.initialItem;
    return switch (initial) {
      final AdminCourseInfo item => item.status,
      final AdminCurriculumSubject item => item.status,
      final AdminProject item => item.status,
      final AdminTestimonial item => item.status,
      final AdminEvent item => item.status,
      final AdminFaq item => item.status,
      final AdminQuizQuestion item => item.status,
      _ => null,
    };
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    final initialStatus = _extractInitialStatus();
    if (!widget.isCoordinator &&
        _isEditing &&
        initialStatus == ContentStatus.publicado) {
      final confirmed = await confirmEditorPublishedDowngrade(context);
      if (!confirmed || !mounted) return;
    }

    final builtItem = _buildItem();

    setState(() => _isSaving = true);
    final success = await widget.onSubmit(builtItem);
    if (!mounted) return;
    setState(() => _isSaving = false);

    if (success) {
      Navigator.of(context).pop(true);
    }
  }

  Object _buildItem() {
    switch (widget.resource) {
      case AdminContentResource.course:
        final initial = widget.initialItem as AdminCourseInfo?;
        return AdminCourseInfo(
          id: initial?.id ?? '',
          status: _status,
          audit: initial?.audit,
          slug: _ctrl('slug').text.trim(),
          title: _ctrl('title').text.trim(),
          summary: _ctrl('summary').text.trim(),
          graduateProfile: _ctrl('graduate_profile').text.trim(),
          durationSemesters: int.parse(_ctrl('duration_semesters').text.trim()),
          shifts: _parseCsv(_ctrl('shifts').text),
          admissionForms: _parseCsv(_ctrl('admission_forms').text),
        );
      case AdminContentResource.curriculum:
        final initial = widget.initialItem as AdminCurriculumSubject?;
        return AdminCurriculumSubject(
          id: initial?.id ?? '',
          status: _status,
          audit: initial?.audit,
          code: _ctrl('code').text.trim(),
          name: _ctrl('name').text.trim(),
          semester: int.parse(_ctrl('semester').text.trim()),
          workloadHours: int.parse(_ctrl('workload_hours').text.trim()),
          description: _ctrl('description').text.trim(),
        );
      case AdminContentResource.projects:
        final initial = widget.initialItem as AdminProject?;
        return AdminProject(
          id: initial?.id ?? '',
          status: _status,
          audit: initial?.audit,
          title: _ctrl('title').text.trim(),
          summary: _ctrl('summary').text.trim(),
          description: _ctrl('description').text.trim(),
          semesterLabel: _ctrl('semester_label').text.trim(),
          technologies: _parseCsv(_ctrl('technologies').text),
          authors: _parseCsv(_ctrl('authors').text),
          imageUrl: _optionalString(_ctrl('image_url').text),
          repositoryUrl: _optionalString(_ctrl('repository_url').text),
        );
      case AdminContentResource.testimonials:
        final initial = widget.initialItem as AdminTestimonial?;
        final rawYear = _ctrl('graduation_year').text.trim();
        return AdminTestimonial(
          id: initial?.id ?? '',
          status: _status,
          audit: initial?.audit,
          authorName: _ctrl('author_name').text.trim(),
          authorRole: _authorRole,
          graduationYear: rawYear.isEmpty ? null : int.parse(rawYear),
          quote: _ctrl('quote').text.trim(),
          photoUrl: _optionalString(_ctrl('photo_url').text),
        );
      case AdminContentResource.events:
        final initial = widget.initialItem as AdminEvent?;
        final latText = _ctrl('latitude').text.trim();
        final lngText = _ctrl('longitude').text.trim();
        return AdminEvent(
          id: initial?.id ?? '',
          status: _status,
          audit: initial?.audit,
          title: _ctrl('title').text.trim(),
          description: _ctrl('description').text.trim(),
          eventType: _eventType,
          locationName: _ctrl('location_name').text.trim(),
          latitude: latText.isEmpty ? null : _parseDouble(latText),
          longitude: lngText.isEmpty ? null : _parseDouble(lngText),
          startsAt: DateTime.parse(_ctrl('starts_at').text.trim()).toUtc(),
          endsAt: DateTime.parse(_ctrl('ends_at').text.trim()).toUtc(),
          qrToken: _ctrl('qr_token').text.trim(),
        );
      case AdminContentResource.faqs:
        final initial = widget.initialItem as AdminFaq?;
        return AdminFaq(
          id: initial?.id ?? '',
          status: _status,
          audit: initial?.audit,
          question: _ctrl('question').text.trim(),
          answer: _ctrl('answer').text.trim(),
          displayOrder: int.parse(_ctrl('display_order').text.trim()),
        );
      case AdminContentResource.quizQuestions:
        throw StateError('Quiz uses QuizQuestionFormDialog');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final actionLabel = _isEditing ? 'Editar' : 'Novo';

    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 760),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '$actionLabel — ${widget.resource.label}',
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
                        ..._buildResourceFields(context),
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

  List<Widget> _buildResourceFields(BuildContext context) {
    return switch (widget.resource) {
      AdminContentResource.course => _buildCourseFields(),
      AdminContentResource.curriculum => _buildCurriculumFields(),
      AdminContentResource.projects => _buildProjectFields(),
      AdminContentResource.testimonials => _buildTestimonialFields(),
      AdminContentResource.events => _buildEventFields(context),
      AdminContentResource.faqs => _buildFaqFields(),
      AdminContentResource.quizQuestions => const <Widget>[],
    };
  }

  List<Widget> _buildCourseFields() {
    return [
      DsTextField(
        key: const Key('course_slug_field'),
        controller: _ctrl('slug'),
        label: 'Identificador na URL',
        hintText: 'dsm-fatec',
        enabled: !_isSaving,
        validator: _requiredValidator('Informe o identificador na URL.'),
      ),
      const SizedBox(height: AppSpacing.md),
      DsTextField(
        key: const Key('course_title_field'),
        controller: _ctrl('title'),
        label: 'Título do curso',
        enabled: !_isSaving,
        validator: _requiredValidator('Informe o título.'),
      ),
      const SizedBox(height: AppSpacing.md),
      DsTextField(
        key: const Key('course_summary_field'),
        controller: _ctrl('summary'),
        label: 'Resumo',
        maxLines: 3,
        enabled: !_isSaving,
        validator: _requiredValidator('Informe o resumo.'),
      ),
      const SizedBox(height: AppSpacing.md),
      DsTextField(
        key: const Key('course_graduate_profile_field'),
        controller: _ctrl('graduate_profile'),
        label: 'Perfil do egresso',
        maxLines: 3,
        enabled: !_isSaving,
        validator: _requiredValidator('Informe o perfil do egresso.'),
      ),
      const SizedBox(height: AppSpacing.md),
      DsTextField(
        key: const Key('course_duration_field'),
        controller: _ctrl('duration_semesters'),
        label: 'Duração (semestres)',
        keyboardType: TextInputType.number,
        enabled: !_isSaving,
        validator: (v) => _intRangeValidator(v, min: 1, max: 12),
      ),
      const SizedBox(height: AppSpacing.md),
      DsTextField(
        key: const Key('course_shifts_field'),
        controller: _ctrl('shifts'),
        label: 'Turnos (separados por vírgula)',
        hintText: 'Matutino, Noturno',
        enabled: !_isSaving,
      ),
      const SizedBox(height: AppSpacing.md),
      DsTextField(
        key: const Key('course_admission_forms_field'),
        controller: _ctrl('admission_forms'),
        label: 'Formas de ingresso (separadas por vírgula)',
        hintText: 'Vestibular Fatec, Provão Paulista',
        enabled: !_isSaving,
      ),
    ];
  }

  List<Widget> _buildCurriculumFields() {
    return [
      DsTextField(
        key: const Key('curriculum_code_field'),
        controller: _ctrl('code'),
        label: 'Código da disciplina',
        hintText: 'DSM-101',
        enabled: !_isSaving,
        validator: _requiredValidator('Informe o código.'),
      ),
      const SizedBox(height: AppSpacing.md),
      DsTextField(
        key: const Key('curriculum_name_field'),
        controller: _ctrl('name'),
        label: 'Nome da disciplina',
        enabled: !_isSaving,
        validator: _requiredValidator('Informe o nome.'),
      ),
      const SizedBox(height: AppSpacing.md),
      DsTextField(
        key: const Key('curriculum_semester_field'),
        controller: _ctrl('semester'),
        label: 'Semestre (1 a 6)',
        keyboardType: TextInputType.number,
        enabled: !_isSaving,
        validator: (v) => _intRangeValidator(v, min: 1, max: 6),
      ),
      const SizedBox(height: AppSpacing.md),
      DsTextField(
        key: const Key('curriculum_workload_field'),
        controller: _ctrl('workload_hours'),
        label: 'Carga horária (horas)',
        keyboardType: TextInputType.number,
        enabled: !_isSaving,
        validator: (v) => _intRangeValidator(v, min: 1, max: 32767),
      ),
      const SizedBox(height: AppSpacing.md),
      DsTextField(
        key: const Key('curriculum_description_field'),
        controller: _ctrl('description'),
        label: 'Ementa / Descrição',
        maxLines: 4,
        enabled: !_isSaving,
        validator: _requiredValidator('Informe a descrição.'),
      ),
    ];
  }

  List<Widget> _buildProjectFields() {
    return [
      DsTextField(
        key: const Key('project_title_field'),
        controller: _ctrl('title'),
        label: 'Título do projeto',
        enabled: !_isSaving,
        validator: _requiredValidator('Informe o título.'),
      ),
      const SizedBox(height: AppSpacing.md),
      DsTextField(
        key: const Key('project_summary_field'),
        controller: _ctrl('summary'),
        label: 'Resumo',
        maxLines: 2,
        enabled: !_isSaving,
        validator: _requiredValidator('Informe o resumo.'),
      ),
      const SizedBox(height: AppSpacing.md),
      DsTextField(
        key: const Key('project_description_field'),
        controller: _ctrl('description'),
        label: 'Descrição completa',
        maxLines: 4,
        enabled: !_isSaving,
        validator: _requiredValidator('Informe a descrição.'),
      ),
      const SizedBox(height: AppSpacing.md),
      DsTextField(
        key: const Key('project_semester_field'),
        controller: _ctrl('semester_label'),
        label: 'Semestre / Turma',
        hintText: '4º Semestre - 2026/1',
        enabled: !_isSaving,
        validator: _requiredValidator('Informe o semestre.'),
      ),
      const SizedBox(height: AppSpacing.md),
      DsTextField(
        key: const Key('project_technologies_field'),
        controller: _ctrl('technologies'),
        label: 'Tecnologias (separadas por vírgula)',
        hintText: 'Flutter, FastAPI, PostgreSQL',
        enabled: !_isSaving,
      ),
      const SizedBox(height: AppSpacing.md),
      DsTextField(
        key: const Key('project_authors_field'),
        controller: _ctrl('authors'),
        label: 'Autores (separados por vírgula)',
        enabled: !_isSaving,
      ),
      const SizedBox(height: AppSpacing.md),
      DsTextField(
        key: const Key('project_image_url_field'),
        controller: _ctrl('image_url'),
        label: 'URL da imagem (opcional)',
        keyboardType: TextInputType.url,
        enabled: !_isSaving,
      ),
      const SizedBox(height: AppSpacing.md),
      DsTextField(
        key: const Key('project_repository_url_field'),
        controller: _ctrl('repository_url'),
        label: 'URL do repositório (opcional)',
        keyboardType: TextInputType.url,
        enabled: !_isSaving,
      ),
    ];
  }

  List<Widget> _buildTestimonialFields() {
    return [
      DsTextField(
        key: const Key('testimonial_author_name_field'),
        controller: _ctrl('author_name'),
        label: 'Nome do autor',
        enabled: !_isSaving,
        validator: _requiredValidator('Informe o nome do autor.'),
      ),
      const SizedBox(height: AppSpacing.md),
      DropdownButtonFormField<TestimonialAuthorRole>(
        key: const Key('testimonial_author_role_field'),
        initialValue: _authorRole,
        decoration: const InputDecoration(labelText: 'Perfil do autor'),
        items: [
          for (final role in TestimonialAuthorRole.values)
            DropdownMenuItem(value: role, child: Text(role.label)),
        ],
        onChanged: _isSaving
            ? null
            : (value) {
                if (value != null) {
                  setState(() => _authorRole = value);
                }
              },
      ),
      const SizedBox(height: AppSpacing.md),
      DsTextField(
        key: const Key('testimonial_graduation_year_field'),
        controller: _ctrl('graduation_year'),
        label: 'Ano de conclusão (opcional)',
        keyboardType: TextInputType.number,
        enabled: !_isSaving,
        validator: (value) {
          final trimmed = value?.trim() ?? '';
          if (trimmed.isEmpty) return null;
          return _intRangeValidator(trimmed, min: 2015, max: 2100);
        },
      ),
      const SizedBox(height: AppSpacing.md),
      DsTextField(
        key: const Key('testimonial_quote_field'),
        controller: _ctrl('quote'),
        label: 'Depoimento',
        maxLines: 4,
        enabled: !_isSaving,
        validator: _requiredValidator('Informe o depoimento.'),
      ),
      const SizedBox(height: AppSpacing.md),
      DsTextField(
        key: const Key('testimonial_photo_url_field'),
        controller: _ctrl('photo_url'),
        label: 'URL da foto (opcional)',
        keyboardType: TextInputType.url,
        enabled: !_isSaving,
      ),
    ];
  }

  List<Widget> _buildEventFields(BuildContext context) {
    final theme = Theme.of(context);
    return [
      DsTextField(
        key: const Key('event_title_field'),
        controller: _ctrl('title'),
        label: 'Título do evento',
        enabled: !_isSaving,
        validator: _requiredValidator('Informe o título do evento.'),
      ),
      const SizedBox(height: AppSpacing.md),
      DsTextField(
        key: const Key('event_description_field'),
        controller: _ctrl('description'),
        label: 'Descrição',
        maxLines: 3,
        enabled: !_isSaving,
        validator: _requiredValidator('Informe a descrição do evento.'),
      ),
      const SizedBox(height: AppSpacing.md),
      DropdownButtonFormField<AdminEventType>(
        key: const Key('event_type_field'),
        initialValue: _eventType,
        decoration: const InputDecoration(labelText: 'Tipo de evento'),
        items: [
          for (final type in AdminEventType.values)
            DropdownMenuItem(value: type, child: Text(type.label)),
        ],
        onChanged: _isSaving
            ? null
            : (value) {
                if (value != null) {
                  setState(() => _eventType = value);
                }
              },
      ),
      const SizedBox(height: AppSpacing.md),
      DsTextField(
        key: const Key('event_location_field'),
        controller: _ctrl('location_name'),
        label: 'Local',
        enabled: !_isSaving,
        validator: _requiredValidator('Informe o local do evento.'),
      ),
      const SizedBox(height: AppSpacing.md),
      DsTextField(
        key: const Key('event_starts_at_field'),
        controller: _ctrl('starts_at'),
        label: 'Data e hora de início',
        hintText: '2026-12-10 14:00',
        helperText: 'Formato: AAAA-MM-DD HH:MM',
        enabled: !_isSaving,
        validator: (value) {
          final trimmed = value?.trim() ?? '';
          if (trimmed.isEmpty) {
            return 'Informe a data e hora de início.';
          }
          if (DateTime.tryParse(trimmed) == null) {
            return 'Data/hora de início inválida.';
          }
          return null;
        },
      ),
      const SizedBox(height: AppSpacing.md),
      DsTextField(
        key: const Key('event_ends_at_field'),
        controller: _ctrl('ends_at'),
        label: 'Data e hora de término',
        hintText: '2026-12-10 18:00',
        helperText: 'Formato: AAAA-MM-DD HH:MM',
        enabled: !_isSaving,
        validator: (value) {
          final trimmed = value?.trim() ?? '';
          if (trimmed.isEmpty) {
            return 'Informe a data e hora de término.';
          }
          final endsAt = DateTime.tryParse(trimmed);
          if (endsAt == null) {
            return 'Data/hora de término inválida.';
          }
          final startsAt = DateTime.tryParse(_ctrl('starts_at').text.trim());
          if (startsAt != null && !endsAt.isAfter(startsAt)) {
            return 'A data de término deve ser posterior à data de início.';
          }
          return null;
        },
      ),
      const SizedBox(height: AppSpacing.md),
      DsTextField(
        key: const Key('event_latitude_field'),
        controller: _ctrl('latitude'),
        label: 'Latitude (opcional)',
        hintText: '-23.5505',
        keyboardType: const TextInputType.numberWithOptions(
          signed: true,
          decimal: true,
        ),
        enabled: !_isSaving,
        validator: (value) {
          final trimmed = value?.trim() ?? '';
          final otherTrimmed = _ctrl('longitude').text.trim();
          if (trimmed.isEmpty && otherTrimmed.isNotEmpty) {
            return 'Informe latitude e longitude juntas.';
          }
          if (trimmed.isEmpty) return null;
          final parsed = _parseDouble(trimmed);
          if (parsed == null || parsed < -90 || parsed > 90) {
            return 'Latitude deve estar entre -90 e 90.';
          }
          return null;
        },
      ),
      const SizedBox(height: AppSpacing.md),
      DsTextField(
        key: const Key('event_longitude_field'),
        controller: _ctrl('longitude'),
        label: 'Longitude (opcional)',
        hintText: '-46.6333',
        keyboardType: const TextInputType.numberWithOptions(
          signed: true,
          decimal: true,
        ),
        enabled: !_isSaving,
        validator: (value) {
          final trimmed = value?.trim() ?? '';
          final otherTrimmed = _ctrl('latitude').text.trim();
          if (trimmed.isEmpty && otherTrimmed.isNotEmpty) {
            return 'Informe latitude e longitude juntas.';
          }
          if (trimmed.isEmpty) return null;
          final parsed = _parseDouble(trimmed);
          if (parsed == null || parsed < -180 || parsed > 180) {
            return 'Longitude deve estar entre -180 e 180.';
          }
          return null;
        },
      ),
      const SizedBox(height: AppSpacing.sm),
      Text(
        'Quando informadas as coordenadas, a validação de presença utiliza o raio institucional padrão de 150 m.',
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
      const SizedBox(height: AppSpacing.md),
      DsTextField(
        key: const Key('event_qr_token_field'),
        controller: _ctrl('qr_token'),
        label: 'Token QR (opcional)',
        hintText: 'Gerado automaticamente se vazio',
        enabled: !_isSaving,
      ),
    ];
  }

  List<Widget> _buildFaqFields() {
    return [
      DsTextField(
        key: const Key('faq_question_field'),
        controller: _ctrl('question'),
        label: 'Pergunta',
        maxLines: 2,
        enabled: !_isSaving,
        validator: _requiredValidator('Informe a pergunta.'),
      ),
      const SizedBox(height: AppSpacing.md),
      DsTextField(
        key: const Key('faq_answer_field'),
        controller: _ctrl('answer'),
        label: 'Resposta',
        maxLines: 4,
        enabled: !_isSaving,
        validator: _requiredValidator('Informe a resposta.'),
      ),
      const SizedBox(height: AppSpacing.md),
      DsTextField(
        key: const Key('faq_display_order_field'),
        controller: _ctrl('display_order'),
        label: 'Ordem de exibição',
        keyboardType: TextInputType.number,
        enabled: !_isSaving,
        validator: (v) => _intRangeValidator(v, min: 0),
      ),
    ];
  }

  FormFieldValidator<String> _requiredValidator(String message) {
    return (value) {
      if (value == null || value.trim().isEmpty) {
        return message;
      }
      return null;
    };
  }

  String? _intRangeValidator(String? value, {int? min, int? max}) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'Campo obrigatório.';
    }
    final parsed = int.tryParse(trimmed);
    if (parsed == null) {
      return 'Informe um número inteiro válido.';
    }
    if (min != null && parsed < min) {
      return 'Valor mínimo: $min.';
    }
    if (max != null && parsed > max) {
      return 'Valor máximo: $max.';
    }
    return null;
  }

  double? _parseDouble(String raw) =>
      double.tryParse(raw.trim().replaceAll(',', '.'));

  List<String> _parseCsv(String raw) {
    return raw
        .split(',')
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .toList();
  }

  String _formatCsv(List<String> values) => values.join(', ');

  String? _optionalString(String raw) {
    final trimmed = raw.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
}
