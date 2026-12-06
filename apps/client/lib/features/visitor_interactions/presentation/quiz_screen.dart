import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/cache/offline_mode_banner.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/network/api/api_exceptions.dart';
import '../../../core/telemetry/telemetry_dispatcher.dart';
import '../../../core/telemetry/telemetry_gatekeeper.dart';
import '../../public_content/presentation/widgets/public_content_states.dart';
import '../data/visitor_interaction_models.dart';
import '../data/visitor_interactions_repository.dart';

class QuizScreen extends ConsumerStatefulWidget {
  const QuizScreen({super.key});

  @override
  ConsumerState<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends ConsumerState<QuizScreen> {
  static const Uuid _uuid = Uuid();
  static const List<String> _dimensionOrder = [
    'frontend_mobile',
    'backend_dados',
    'infra_iot',
    'fullstack',
  ];
  static const Set<String> _staleQuizCodes = {
    'incomplete_quiz_answers',
    'invalid_quiz_option',
    'quiz_not_available',
  };

  late final String _ephemeralSessionId = _uuid.v4();
  int _currentIndex = 0;
  final Map<String, String> _selectedOptions = {};
  bool _isSubmitting = false;
  String? _submitError;
  bool _isStaleQuizError = false;
  QuizSubmissionResult? _result;

  Future<void> _refresh() async {
    setState(() {
      _submitError = null;
      _isStaleQuizError = false;
    });
    ref.invalidate(quizQuestionsProvider);
    try {
      await ref.read(quizQuestionsProvider.future);
    } catch (_) {}
  }

  void _resetQuiz() {
    setState(() {
      _currentIndex = 0;
      _selectedOptions.clear();
      _submitError = null;
      _isStaleQuizError = false;
      _result = null;
    });
  }

  Future<void> _submitQuiz(List<QuizQuestion> questions) async {
    if (_isSubmitting) return;
    setState(() {
      _isSubmitting = true;
      _submitError = null;
      _isStaleQuizError = false;
    });

    final gatekeeper = ref.read(telemetryGatekeeperProvider);
    final activeSession = gatekeeper.currentSessionId?.trim();
    final sessionId = (activeSession != null && activeSession.isNotEmpty)
        ? activeSession
        : _ephemeralSessionId;

    final answers = [
      for (final q in questions)
        if (_selectedOptions[q.id] != null)
          QuizAnswer(questionId: q.id, optionId: _selectedOptions[q.id]!),
    ];

    try {
      final result = await ref
          .read(visitorInteractionsRepositoryProvider)
          .submitQuiz(sessionId: sessionId, answers: answers);

      if (mounted) {
        try {
          final dispatcher = ref.read(telemetryDispatcherProvider);
          await dispatcher.dispatchQuizResponse(
            submissionId: result.submissionId,
            dominantProfile: result.dominantProfile,
            percentages: result.percentages,
          );
        } catch (_) {}
      }

      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _result = result;
      });
    } on NetworkOfflineException {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _submitError =
            'Sem conexão com a internet para calcular seu resultado agora. Suas respostas foram mantidas para tentar novamente.';
      });
    } on ValidationException catch (error) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _submitError = error.message;
        _isStaleQuizError = _staleQuizCodes.contains(error.code);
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
    final asyncQuestions = ref.watch(quizQuestionsProvider);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final customColors = context.customColors;

    return asyncQuestions.when(
      skipLoadingOnRefresh: asyncQuestions.hasValue,
      loading: () => const PublicLoadingView(
        message: 'Carregando questionário vocacional...',
      ),
      error: (error, _) => PublicErrorView(
        error: error,
        onRetry: () => ref.invalidate(quizQuestionsProvider),
      ),
      data: (cached) {
        final questions = cached.data;
        if (questions.isEmpty) {
          return PublicPageFrame(
            maxWidth: 820,
            onRefresh: _refresh,
            child: const PublicEmptyView(
              title: 'Questionário indisponível',
              message:
                  'Ainda não há perguntas publicadas para o quiz vocacional do curso DSM.',
              icon: Icons.quiz_outlined,
            ),
          );
        }

        if (_result != null) {
          return PublicPageFrame(
            maxWidth: 820,
            onRefresh: _refresh,
            child: _QuizResultView(
              result: _result!,
              dimensionOrder: _dimensionOrder,
              onRetake: _resetQuiz,
              onShare: () {
                final res = _result!;
                unawaited(
                  sharePublicContent(
                    ref: ref,
                    context: context,
                    contentType: 'quiz_result',
                    contentId: res.submissionId,
                    subject: 'Meu perfil no Quiz Vocacional DSM',
                    text:
                        'Fiz o Quiz Vocacional do DSM Conecta (FATEC Zona Sul) e meu perfil predominante foi: ${res.profileTitle}! ${res.profileDescription}',
                  ),
                );
              },
            ),
          );
        }

        final safeIndex = _currentIndex.clamp(0, questions.length - 1);
        final question = questions[safeIndex];
        final selectedOptionId = _selectedOptions[question.id];
        final isLastQuestion = safeIndex == questions.length - 1;
        final progress = (safeIndex + 1) / questions.length;

        return PublicPageFrame(
          maxWidth: 820,
          onRefresh: _refresh,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (cached.isFromCache) ...[
                OfflineModeBanner(
                  cachedAt: cached.cachedAt,
                  isRefreshing: asyncQuestions.isRefreshing,
                  onRefresh: () => unawaited(_refresh()),
                ),
                const SizedBox(height: AppSpacing.md),
              ],
              Text(
                'Quiz Vocacional DSM',
                style: theme.textTheme.headlineSmall,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Descubra qual área do curso de Desenvolvimento de Software Multiplataforma mais combina com seu perfil.',
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Text(
                      'Pergunta ${safeIndex + 1} de ${questions.length}',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: colorScheme.primary,
                      ),
                    ),
                  ),
                  Text(
                    '${(progress * 100).round()}%',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              ClipRRect(
                borderRadius: AppRadius.borderFull,
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 8,
                  semanticsLabel:
                      'Progresso: pergunta ${safeIndex + 1} de ${questions.length}',
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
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
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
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
                          if (_isStaleQuizError) ...[
                            const SizedBox(height: AppSpacing.sm),
                            DsButton(
                              label: 'Atualizar perguntas',
                              icon: Icons.refresh,
                              variant: DsButtonVariant.secondary,
                              size: DsButtonSize.small,
                              onPressed: () {
                                _resetQuiz();
                                unawaited(_refresh());
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
              ],
              DsCard(
                accentColor: customColors.brandAccent,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      question.prompt,
                      style: theme.textTheme.titleLarge,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    for (final option in question.options) ...[
                      _QuizOptionTile(
                        label: option.label,
                        selected: selectedOptionId == option.id,
                        onTap: _isSubmitting
                            ? null
                            : () => setState(() {
                                  _selectedOptions[question.id] = option.id;
                                  _submitError = null;
                                  _isStaleQuizError = false;
                                }),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  DsButton(
                    label: 'Anterior',
                    icon: Icons.arrow_back,
                    variant: DsButtonVariant.outlined,
                    onPressed: safeIndex > 0 && !_isSubmitting
                        ? () => setState(() => _currentIndex = safeIndex - 1)
                        : null,
                  ),
                  if (isLastQuestion)
                    DsButton(
                      label: 'Ver Resultado',
                      icon: Icons.check_circle_outline,
                      isLoading: _isSubmitting,
                      onPressed: selectedOptionId != null && !_isSubmitting
                          ? () => unawaited(_submitQuiz(questions))
                          : null,
                    )
                  else
                    DsButton(
                      label: 'Próxima',
                      icon: Icons.arrow_forward,
                      onPressed: selectedOptionId != null && !_isSubmitting
                          ? () => setState(() => _currentIndex = safeIndex + 1)
                          : null,
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _QuizOptionTile extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  const _QuizOptionTile({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Semantics(
      selected: selected,
      child: DsCard(
        accentColor: selected ? colorScheme.primary : null,
        onTap: onTap,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Icon(
              selected
                  ? Icons.radio_button_checked
                  : Icons.radio_button_off,
              color: selected
                  ? colorScheme.primary
                  : colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Text(
                label,
                style: theme.textTheme.bodyLarge?.copyWith(
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuizResultView extends StatelessWidget {
  final QuizSubmissionResult result;
  final List<String> dimensionOrder;
  final VoidCallback onRetake;
  final VoidCallback onShare;

  const _QuizResultView({
    required this.result,
    required this.dimensionOrder,
    required this.onRetake,
    required this.onShare,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final customColors = context.customColors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DsCard(
          accentColor: customColors.brandAccent,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DsBadge(
                label:
                    'Perfil predominante • ${quizProfileDisplayLabel(result.dominantProfile)}',
                tone: DsBadgeTone.primary,
                icon: Icons.auto_awesome_outlined,
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                result.profileTitle,
                style: theme.textTheme.headlineSmall,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                result.profileDescription,
                style: theme.textTheme.bodyLarge,
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Semantics(
          liveRegion: true,
          child: DecoratedBox(
            key: const Key('quiz_rn06_disclaimer'),
            decoration: BoxDecoration(
              color: customColors.warningContainer,
              borderRadius: AppRadius.borderMd,
              border: Border.all(color: customColors.warning),
            ),
            child: Padding(
              padding: AppSpacing.cardPadding,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.info_outline,
                    color: customColors.onWarningContainer,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Aviso Orientativo (RN06)',
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: customColors.onWarningContainer,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          result.disclaimer,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: customColors.onWarningContainer,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        DsCard.institutional(
          title: 'Distribuição de Afinidade',
          leading: const Icon(Icons.bar_chart_outlined),
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final key in dimensionOrder) ...[
                _ScoreBarRow(
                  label: quizProfileDisplayLabel(key),
                  percentage: result.percentages[key] ?? 0.0,
                  score: result.scores[key] ?? 0,
                  isDominant: key == result.dominantProfile,
                ),
                const SizedBox(height: AppSpacing.md),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            DsButton(
              label: 'Compartilhar Resultado',
              icon: Icons.share_outlined,
              onPressed: onShare,
            ),
            DsButton(
              label: 'Refazer Quiz',
              icon: Icons.replay,
              variant: DsButtonVariant.outlined,
              onPressed: onRetake,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Submissão registrada em ${formatLocalDateTime(result.submittedAt)}.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _ScoreBarRow extends StatelessWidget {
  final String label;
  final double percentage;
  final int score;
  final bool isDominant;

  const _ScoreBarRow({
    required this.label,
    required this.percentage,
    required this.score,
    required this.isDominant,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final clampedFraction = (percentage / 100.0).clamp(0.0, 1.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              label,
              style: theme.textTheme.titleSmall?.copyWith(
                color: isDominant
                    ? colorScheme.primary
                    : colorScheme.onSurface,
              ),
            ),
            DsBadge(
              label: '${percentage.toStringAsFixed(1)}% ($score pts)',
              tone: isDominant ? DsBadgeTone.primary : DsBadgeTone.neutral,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        ClipRRect(
          borderRadius: AppRadius.borderFull,
          child: LinearProgressIndicator(
            value: clampedFraction,
            minHeight: 8,
            color: isDominant ? colorScheme.primary : colorScheme.secondary,
          ),
        ),
      ],
    );
  }
}
