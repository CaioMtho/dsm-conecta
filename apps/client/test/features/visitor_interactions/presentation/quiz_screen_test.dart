import 'package:client/core/cache/cached_result.dart';
import 'package:client/core/cache/offline_mode_banner.dart';
import 'package:client/core/design_system/design_system.dart';
import 'package:client/core/network/api/api_exceptions.dart';
import 'package:client/core/network/mqtt/mqtt_config.dart';
import 'package:client/core/network/mqtt/mqtt_service.dart';
import 'package:client/core/privacy/consent_state.dart';
import 'package:client/core/share/share_service.dart';
import 'package:client/core/telemetry/platform_source_detector.dart';
import 'package:client/core/telemetry/telemetry_dispatcher.dart';
import 'package:client/core/telemetry/telemetry_gatekeeper.dart';
import 'package:client/features/visitor_interactions/data/visitor_interaction_models.dart';
import 'package:client/features/visitor_interactions/data/visitor_interactions_repository.dart';
import 'package:client/features/visitor_interactions/presentation/quiz_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/fake_mqtt_transport_client.dart';

class _FakeQuizRepository extends Fake implements VisitorInteractionsRepository {
  bool isFromCache = false;
  Object? submitError;
  List<QuizAnswer>? submittedAnswers;
  String? submittedSessionId;

  final List<QuizQuestion> questions = const [
    QuizQuestion(
      id: 'q1',
      prompt: 'O que você mais gosta de construir?',
      displayOrder: 1,
      options: [
        QuizOption(id: 'o1a', label: 'Interfaces interativas', displayOrder: 1),
        QuizOption(id: 'o1b', label: 'APIs e bancos de dados', displayOrder: 2),
      ],
    ),
    QuizQuestion(
      id: 'q2',
      prompt: 'Qual desafio te motiva mais?',
      displayOrder: 2,
      options: [
        QuizOption(id: 'o2a', label: 'Conectar sensores IoT', displayOrder: 1),
        QuizOption(id: 'o2b', label: 'Entregar produto ponta a ponta', displayOrder: 2),
      ],
    ),
  ];

  @override
  Future<CachedResult<List<QuizQuestion>>> getQuizQuestions() async {
    return CachedResult(
      data: questions,
      isFromCache: isFromCache,
      cachedAt: DateTime.utc(2026, 12, 6, 17, 0),
    );
  }

  @override
  Future<QuizSubmissionResult> submitQuiz({
    required String sessionId,
    required List<QuizAnswer> answers,
  }) async {
    submittedSessionId = sessionId;
    submittedAnswers = answers;
    if (submitError != null) {
      throw submitError!;
    }
    return QuizSubmissionResult(
      submissionId: 'sub-99',
      sessionId: sessionId,
      dominantProfile: 'fullstack',
      profileTitle: 'Desenvolvimento Full-Stack Multiplataforma',
      profileDescription: 'Perfil versátil entre front-end, back-end e nuvem.',
      scores: const {
        'frontend_mobile': 3,
        'backend_dados': 3,
        'infra_iot': 1,
        'fullstack': 5,
      },
      percentages: const {
        'frontend_mobile': 25.0,
        'backend_dados': 25.0,
        'infra_iot': 8.3,
        'fullstack': 41.7,
      },
      disclaimer:
          'Este resultado é meramente orientativo e não produz qualquer efeito sobre o processo seletivo.',
      submittedAt: DateTime.utc(2026, 12, 6, 17, 20),
    );
  }
}

void main() {
  group('QuizScreen (RF09, RN06)', () {
    testWidgets('completes step-by-step quiz, displays RN06 disclaimer, shares result, emits telemetry and retakes', (tester) async {
      final repo = _FakeQuizRepository()..isFromCache = true;
      final transport = FakeMqttTransportClient();
      addTearDown(transport.dispose);
      final mqttService = MqttService(
        config: const MqttConfig(),
        transport: transport,
      );
      await mqttService.connect();

      const gatekeeper = TelemetryGatekeeper(
        consent: ConsentState(
          status: ConsentStatus.accepted,
          telemetryAccepted: true,
          sensorsAccepted: false,
        ),
        sessionId: '550e8400-e29b-41d4-a716-446655440000',
      );
      final dispatcher = TelemetryDispatcher(
        gatekeeper: gatekeeper,
        mqttService: mqttService,
        platformSourceDetector: const PlatformSourceDetector(),
      );

      String? sharedText;
      final shareService = ShareService(
        nativeShare: ({required text, subject}) async {
          sharedText = text;
        },
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            visitorInteractionsRepositoryProvider.overrideWithValue(repo),
            telemetryGatekeeperProvider.overrideWithValue(gatekeeper),
            telemetryDispatcherProvider.overrideWithValue(dispatcher),
            shareServiceProvider.overrideWithValue(shareService),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const Scaffold(body: QuizScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(OfflineModeBanner), findsOneWidget);
      expect(find.text('Pergunta 1 de 2'), findsOneWidget);
      expect(find.text('O que você mais gosta de construir?'), findsOneWidget);

      await tester.tap(find.text('Interfaces interativas'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Próxima'));
      await tester.pumpAndSettle();

      expect(find.text('Pergunta 2 de 2'), findsOneWidget);
      await tester.tap(find.text('Entregar produto ponta a ponta'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Ver Resultado'));
      await tester.pumpAndSettle();

      expect(repo.submittedAnswers?.length, 2);
      expect(
        repo.submittedSessionId,
        '550e8400-e29b-41d4-a716-446655440000',
      );
      expect(
        find.text('Desenvolvimento Full-Stack Multiplataforma'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('quiz_rn06_disclaimer')), findsOneWidget);
      expect(find.textContaining('processo seletivo'), findsOneWidget);
      expect(
        transport.lastPublishedTopic,
        TelemetryDispatcher.quizResponseTopic,
      );

      await tester.ensureVisible(find.text('Compartilhar Resultado'));
      await tester.tap(find.text('Compartilhar Resultado'));
      await tester.pumpAndSettle();
      expect(sharedText, contains('Full-Stack'));

      await tester.ensureVisible(find.text('Refazer Quiz'));
      await tester.tap(find.text('Refazer Quiz'));
      await tester.pumpAndSettle();
      expect(find.text('Pergunta 1 de 2'), findsOneWidget);
    });

    testWidgets('shows friendly offline notice on submission without losing selected answers', (tester) async {
      final repo = _FakeQuizRepository()
        ..submitError = const NetworkOfflineException();
      const rejectedGatekeeper = TelemetryGatekeeper(
        consent: ConsentState(
          status: ConsentStatus.rejected,
          telemetryAccepted: false,
          sensorsAccepted: false,
        ),
        sessionId: null,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            visitorInteractionsRepositoryProvider.overrideWithValue(repo),
            telemetryGatekeeperProvider.overrideWithValue(rejectedGatekeeper),
          ],
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: const Scaffold(body: QuizScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Interfaces interativas'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Próxima'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Conectar sensores IoT'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ver Resultado'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Sem conexão'), findsOneWidget);
      expect(find.text('Pergunta 2 de 2'), findsOneWidget);
    });

    testWidgets('offers Atualizar perguntas button on stale 422 submission and supports Anterior navigation', (tester) async {
      final repo = _FakeQuizRepository()
        ..submitError = const ValidationException(
          statusCode: 422,
          code: 'incomplete_quiz_answers',
          message: 'Perguntas atualizadas no servidor.',
        );
      const gatekeeper = TelemetryGatekeeper(
        consent: ConsentState(
          status: ConsentStatus.rejected,
          telemetryAccepted: false,
          sensorsAccepted: false,
        ),
        sessionId: null,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            visitorInteractionsRepositoryProvider.overrideWithValue(repo),
            telemetryGatekeeperProvider.overrideWithValue(gatekeeper),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const Scaffold(body: QuizScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Interfaces interativas'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Próxima'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Anterior'));
      await tester.pumpAndSettle();
      expect(find.text('Pergunta 1 de 2'), findsOneWidget);

      await tester.tap(find.text('Próxima'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Conectar sensores IoT'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ver Resultado'));
      await tester.pumpAndSettle();

      expect(find.text('Atualizar perguntas'), findsOneWidget);
    });
  });
}
