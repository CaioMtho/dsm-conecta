import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/cache/offline_mode_banner.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/network/api/api_exceptions.dart';
import '../../../core/telemetry/telemetry_gatekeeper.dart';
import '../data/public_content_models.dart';
import '../data/public_content_repository.dart';
import 'public_content_providers.dart';
import 'widgets/public_content_states.dart';

class ContactFaqScreen extends ConsumerStatefulWidget {
  static const String defaultSubject = 'Dúvida sobre o curso DSM';

  const ContactFaqScreen({super.key});

  @override
  ConsumerState<ContactFaqScreen> createState() => _ContactFaqScreenState();
}

class _ContactFaqScreenState extends ConsumerState<ContactFaqScreen> {
  static final RegExp _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  final _formKey = GlobalKey<FormState>();
  final _searchController = TextEditingController();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _subjectController = TextEditingController();
  final _messageController = TextEditingController();

  String _searchQuery = '';
  bool _isSubmitting = false;
  ContactMessageReceipt? _receipt;
  String? _submitError;

  @override
  void dispose() {
    _searchController.dispose();
    _nameController.dispose();
    _emailController.dispose();
    _subjectController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    ref.invalidate(faqsProvider);
    try {
      await ref.read(faqsProvider.future);
    } catch (_) {}
  }

  Future<void> _submit() async {
    final formState = _formKey.currentState;
    if (formState == null || !formState.validate()) {
      if (_receipt != null) {
        setState(() => _receipt = null);
      }
      return;
    }

    setState(() {
      _isSubmitting = true;
      _submitError = null;
      _receipt = null;
    });

    final gatekeeper = ref.read(telemetryGatekeeperProvider);
    final rawSubject = _subjectController.text.trim();
    final effectiveSubject = rawSubject.isEmpty
        ? ContactFaqScreen.defaultSubject
        : rawSubject;

    final payload = ContactMessagePayload(
      sessionId: gatekeeper.canEmitTelemetry()
          ? gatekeeper.currentSessionId
          : null,
      senderName: _nameController.text.trim(),
      senderEmail: _emailController.text.trim(),
      subject: effectiveSubject,
      message: _messageController.text.trim(),
    );

    try {
      final receipt = await ref
          .read(publicContentRepositoryProvider)
          .submitContactMessage(payload);
      if (!mounted) return;
      _nameController.clear();
      _emailController.clear();
      _subjectController.clear();
      _messageController.clear();
      setState(() {
        _isSubmitting = false;
        _receipt = receipt;
      });
    } on NetworkOfflineException {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _submitError =
            'Sem conexão com a internet. Sua mensagem foi mantida para você tentar novamente quando estiver online.';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _submitError = friendlyPublicErrorMessage(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final asyncFaqs = ref.watch(faqsProvider);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final customColors = context.customColors;

    return PublicPageFrame(
      maxWidth: 960,
      onRefresh: _refresh,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Dúvidas Frequentes e Contato',
            style: theme.textTheme.headlineSmall,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Consulte as perguntas mais frequentes ou envie sua dúvida diretamente para a coordenação do curso DSM.',
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: AppSpacing.lg),
          DsTextField(
            key: const Key('faq_search_field'),
            controller: _searchController,
            label: 'Buscar nas perguntas frequentes',
            hintText: 'Ex.: gratuito, vestibular, duração...',
            prefixIcon: const Icon(Icons.search),
            onChanged: (value) =>
                setState(() => _searchQuery = value.trim().toLowerCase()),
          ),
          const SizedBox(height: AppSpacing.md),
          asyncFaqs.when(
            skipLoadingOnRefresh: asyncFaqs.hasValue,
            loading: () => const PublicLoadingView(
              message: 'Carregando perguntas frequentes...',
            ),
            error: (error, _) => PublicErrorView(
              error: error,
              onRetry: () => ref.invalidate(faqsProvider),
            ),
            data: (result) {
              final allFaqs = [...result.data.items]
                ..sort((a, b) => a.displayOrder.compareTo(b.displayOrder));
              final filtered = _searchQuery.isEmpty
                  ? allFaqs
                  : allFaqs
                      .where(
                        (item) =>
                            item.question
                                .toLowerCase()
                                .contains(_searchQuery) ||
                            item.answer.toLowerCase().contains(_searchQuery),
                      )
                      .toList(growable: false);

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (result.isFromCache) ...[
                    OfflineModeBanner(
                      cachedAt: result.cachedAt,
                      isRefreshing: asyncFaqs.isRefreshing,
                      onRefresh: () => unawaited(_refresh()),
                    ),
                    const SizedBox(height: AppSpacing.md),
                  ],
                  if (filtered.isEmpty)
                    PublicEmptyView(
                      title: 'Nenhuma pergunta encontrada',
                      message: _searchQuery.isEmpty
                          ? 'Ainda não há perguntas frequentes publicadas.'
                          : 'Nenhuma pergunta corresponde à busca "${_searchController.text.trim()}".',
                      icon: Icons.help_outline,
                      action: _searchQuery.isNotEmpty
                          ? DsButton(
                              label: 'Limpar busca',
                              variant: DsButtonVariant.outlined,
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _searchQuery = '');
                              },
                            )
                          : null,
                    )
                  else
                    for (final item in filtered) ...[
                      DsCard(
                        key: ValueKey(item.id),
                        padding: EdgeInsets.zero,
                        child: ExpansionTile(
                          key: PageStorageKey<String>(item.id),
                          title: Text(
                            item.question,
                            style: theme.textTheme.titleSmall,
                          ),
                          childrenPadding: const EdgeInsets.fromLTRB(
                            AppSpacing.md,
                            0,
                            AppSpacing.md,
                            AppSpacing.md,
                          ),
                          expandedAlignment: Alignment.centerLeft,
                          children: [
                            Text(
                              item.answer,
                              style: theme.textTheme.bodyMedium,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                    ],
                ],
              );
            },
          ),
          const SizedBox(height: AppSpacing.xl),
          DsCard.institutional(
            title: 'Envie sua dúvida à coordenação',
            subtitle:
                'Apenas a mensagem é obrigatória. Nome e e-mail são opcionais.',
            leading: const Icon(Icons.mail_outline),
            body: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_receipt != null) ...[
                    Semantics(
                      liveRegion: true,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: customColors.successContainer,
                          borderRadius: AppRadius.borderMd,
                          border: Border.all(color: customColors.success),
                        ),
                        child: Padding(
                          padding: AppSpacing.cardPadding,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.check_circle_outline,
                                color: customColors.onSuccessContainer,
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: Text(
                                  'Mensagem enviada com sucesso! Protocolo: ${_receipt!.id}',
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: customColors.onSuccessContainer,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                  ],
                  if (_submitError != null) ...[
                    Semantics(
                      liveRegion: true,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: colorScheme.errorContainer,
                          borderRadius: AppRadius.borderMd,
                          border: Border.all(color: colorScheme.error),
                        ),
                        child: Padding(
                          padding: AppSpacing.cardPadding,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.error_outline,
                                color: colorScheme.onErrorContainer,
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: Text(
                                  _submitError!,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: colorScheme.onErrorContainer,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                  ],
                  DsTextField(
                    key: const Key('contact_name_field'),
                    controller: _nameController,
                    enabled: !_isSubmitting,
                    label: 'Seu nome (opcional)',
                    textInputAction: TextInputAction.next,
                    validator: (value) {
                      final trimmed = value?.trim() ?? '';
                      if (trimmed.length > 120) {
                        return 'O nome deve ter no máximo 120 caracteres.';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                  DsTextField(
                    key: const Key('contact_email_field'),
                    controller: _emailController,
                    enabled: !_isSubmitting,
                    label: 'Seu e-mail para retorno (opcional)',
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    validator: (value) {
                      final trimmed = value?.trim() ?? '';
                      if (trimmed.isEmpty) return null;
                      if (!_emailPattern.hasMatch(trimmed)) {
                        return 'Informe um e-mail válido.';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                  DsTextField(
                    key: const Key('contact_subject_field'),
                    controller: _subjectController,
                    enabled: !_isSubmitting,
                    label: 'Assunto (opcional)',
                    hintText: ContactFaqScreen.defaultSubject,
                    textInputAction: TextInputAction.next,
                    validator: (value) {
                      final trimmed = value?.trim() ?? '';
                      if (trimmed.isEmpty) return null;
                      if (trimmed.length < 3) {
                        return 'O assunto deve ter pelo menos 3 caracteres.';
                      }
                      if (trimmed.length > 150) {
                        return 'O assunto deve ter no máximo 150 caracteres.';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                  DsTextField(
                    key: const Key('contact_message_field'),
                    controller: _messageController,
                    enabled: !_isSubmitting,
                    label: 'Mensagem *',
                    hintText: 'Escreva sua dúvida sobre o curso DSM...',
                    maxLines: 5,
                    validator: (value) {
                      final trimmed = value?.trim() ?? '';
                      if (trimmed.length < 10) {
                        return 'A mensagem deve ter pelo menos 10 caracteres.';
                      }
                      if (trimmed.length > 2000) {
                        return 'A mensagem deve ter no máximo 2000 caracteres.';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Align(
                    alignment: Alignment.centerRight,
                    child: DsButton(
                      label: 'Enviar dúvida',
                      icon: Icons.send_outlined,
                      isLoading: _isSubmitting,
                      onPressed: () => unawaited(_submit()),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
