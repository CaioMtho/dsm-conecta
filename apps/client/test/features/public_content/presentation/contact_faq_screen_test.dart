import 'package:client/core/cache/cached_result.dart';
import 'package:client/core/cache/offline_mode_banner.dart';
import 'package:client/core/design_system/design_system.dart';
import 'package:client/core/network/api/api_exceptions.dart';
import 'package:client/core/privacy/consent_state.dart';
import 'package:client/core/telemetry/telemetry_gatekeeper.dart';
import 'package:client/features/public_content/data/public_content_models.dart';
import 'package:client/features/public_content/data/public_content_repository.dart';
import 'package:client/features/public_content/presentation/contact_faq_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeContactRepository extends Fake implements PublicContentRepository {
  bool isFromCache = false;
  Object? submitError;
  ContactMessagePayload? lastSubmittedPayload;

  final List<FaqItem> faqs = const [
    FaqItem(
      id: 'faq-1',
      question: 'O curso DSM é gratuito?',
      answer: 'Sim, por ser ofertado pela FATEC, o curso é 100% gratuito.',
      displayOrder: 1,
    ),
    FaqItem(
      id: 'faq-2',
      question: 'Qual é a duração do curso?',
      answer: 'O curso tem duração de 6 semestres (3 anos).',
      displayOrder: 2,
    ),
  ];

  @override
  Future<CachedResult<PaginatedResult<FaqItem>>> listFaqs({
    int limit = 50,
    int offset = 0,
  }) async {
    return CachedResult(
      data: PaginatedResult(
        items: faqs,
        total: faqs.length,
        limit: limit,
        offset: offset,
      ),
      isFromCache: isFromCache,
      cachedAt: DateTime.utc(2026, 12, 6, 15, 0),
    );
  }

  @override
  Future<ContactMessageReceipt> submitContactMessage(
    ContactMessagePayload payload,
  ) async {
    lastSubmittedPayload = payload;
    if (submitError != null) {
      throw submitError!;
    }
    return ContactMessageReceipt(
      id: 'proto-998877',
      createdAt: DateTime.utc(2026, 12, 6, 16, 0),
      status: 'received',
    );
  }
}

Widget _wrapScreen({
  required _FakeContactRepository repo,
  required TelemetryGatekeeper gatekeeper,
}) {
  return ProviderScope(
    overrides: [
      publicContentRepositoryProvider.overrideWithValue(repo),
      telemetryGatekeeperProvider.overrideWithValue(gatekeeper),
    ],
    child: MaterialApp(
      theme: AppTheme.light(),
      home: const Scaffold(body: ContactFaqScreen()),
    ),
  );
}

void main() {
  group('ContactFaqScreen (RF06)', () {
    testWidgets('filters FAQ accordion, validates form, applies default subject and sends sessionId only with consent', (tester) async {
      final repo = _FakeContactRepository()..isFromCache = true;
      const acceptedGatekeeper = TelemetryGatekeeper(
        consent: ConsentState(
          status: ConsentStatus.accepted,
          telemetryAccepted: true,
          sensorsAccepted: false,
        ),
        sessionId: '550e8400-e29b-41d4-a716-446655440000',
      );

      await tester.pumpWidget(
        _wrapScreen(repo: repo, gatekeeper: acceptedGatekeeper),
      );
      await tester.pumpAndSettle();

      expect(find.byType(OfflineModeBanner), findsOneWidget);
      expect(find.text('O curso DSM é gratuito?'), findsOneWidget);
      expect(find.text('Qual é a duração do curso?'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('faq_search_field')),
        'duração',
      );
      await tester.pumpAndSettle();
      expect(find.text('Qual é a duração do curso?'), findsOneWidget);
      expect(find.text('O curso DSM é gratuito?'), findsNothing);

      await tester.tap(find.text('Qual é a duração do curso?'));
      await tester.pumpAndSettle();
      expect(
        find.text('O curso tem duração de 6 semestres (3 anos).'),
        findsOneWidget,
      );

      final submitBtn = find.text('Enviar dúvida');
      await tester.ensureVisible(submitBtn);
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();
      expect(find.textContaining('pelo menos 10 caracteres'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('contact_email_field')),
        'email-invalido',
      );
      await tester.enterText(
        find.byKey(const Key('contact_message_field')),
        'Gostaria de saber mais sobre o processo seletivo do DSM.',
      );
      await tester.ensureVisible(submitBtn);
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();
      expect(find.textContaining('e-mail válido'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('contact_email_field')),
        'visitante@example.com',
      );
      await tester.ensureVisible(submitBtn);
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();

      expect(repo.lastSubmittedPayload, isNotNull);
      expect(
        repo.lastSubmittedPayload!.subject,
        ContactFaqScreen.defaultSubject,
      );
      expect(
        repo.lastSubmittedPayload!.sessionId,
        '550e8400-e29b-41d4-a716-446655440000',
      );
      expect(find.textContaining('proto-998877'), findsOneWidget);
    });

    testWidgets('preserves typed text and shows friendly message on NetworkOfflineException without leaking sessionId when consent rejected', (tester) async {
      final repo = _FakeContactRepository()
        ..submitError = const NetworkOfflineException();
      const rejectedGatekeeper = TelemetryGatekeeper(
        consent: ConsentState(
          status: ConsentStatus.rejected,
          telemetryAccepted: false,
          sensorsAccepted: false,
        ),
        sessionId: 'should-not-be-sent',
      );

      await tester.pumpWidget(
        _wrapScreen(repo: repo, gatekeeper: rejectedGatekeeper),
      );
      await tester.pumpAndSettle();

      const typedMessage = 'Quais linguagens são ensinadas no primeiro ano?';
      await tester.enterText(
        find.byKey(const Key('contact_message_field')),
        typedMessage,
      );
      final submitBtn = find.text('Enviar dúvida');
      await tester.ensureVisible(submitBtn);
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();

      expect(repo.lastSubmittedPayload?.sessionId, isNull);
      expect(find.textContaining('Sem conexão'), findsOneWidget);
      expect(find.text(typedMessage), findsOneWidget);
    });

    testWidgets('preserves FAQ ExpansionTile identity when search filter changes order', (tester) async {
      final repo = _FakeContactRepository();
      const gatekeeper = TelemetryGatekeeper(
        consent: ConsentState(
          status: ConsentStatus.rejected,
          telemetryAccepted: false,
          sensorsAccepted: false,
        ),
        sessionId: null,
      );

      await tester.pumpWidget(
        _wrapScreen(repo: repo, gatekeeper: gatekeeper),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('O curso DSM é gratuito?'));
      await tester.pumpAndSettle();
      expect(
        find.text('Sim, por ser ofertado pela FATEC, o curso é 100% gratuito.'),
        findsOneWidget,
      );

      await tester.enterText(
        find.byKey(const Key('faq_search_field')),
        'duração',
      );
      await tester.pumpAndSettle();

      expect(
        find.text('O curso tem duração de 6 semestres (3 anos).'),
        findsNothing,
      );
    });
  });
}
