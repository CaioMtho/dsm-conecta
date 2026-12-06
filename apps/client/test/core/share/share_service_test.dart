import 'package:client/core/design_system/design_system.dart';
import 'package:client/core/share/share_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ShareService', () {
    test('uses native share on non-web platforms and returns shared outcome', () async {
      String? sharedText;
      String? sharedSubject;
      final service = ShareService(
        isWebOverride: false,
        nativeShare: ({required text, subject}) async {
          sharedText = text;
          sharedSubject = subject;
        },
        clipboardWriter: (_) async {},
      );

      final outcome = await service.shareText(
        text: 'Conheça o curso DSM na FATEC Zona Sul!',
        subject: 'DSM Conecta',
      );

      expect(outcome, ShareOutcome.shared);
      expect(sharedText, 'Conheça o curso DSM na FATEC Zona Sul!');
      expect(sharedSubject, 'DSM Conecta');
    });

    testWidgets('falls back to clipboard and displays SnackBar when Web share fails', (
      tester,
    ) async {
      String? copiedText;
      final service = ShareService(
        isWebOverride: true,
        nativeShare: ({required text, subject}) async {
          throw Exception('Web Share API unavailable');
        },
        clipboardWriter: (value) async {
          copiedText = value;
        },
      );

      ShareOutcome? outcome;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: Builder(
              builder: (context) => DsButton(
                label: 'Compartilhar',
                onPressed: () async {
                  outcome = await service.shareText(
                    text: 'https://dsm-conecta.duckdns.org/projetos',
                    subject: 'Projetos DSM',
                    context: context,
                  );
                },
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Compartilhar'));
      await tester.pumpAndSettle();

      expect(outcome, ShareOutcome.copiedToClipboard);
      expect(copiedText, 'https://dsm-conecta.duckdns.org/projetos');
      expect(
        find.text('Conteúdo copiado para a área de transferência!'),
        findsOneWidget,
      );
    });

    test('falls back to clipboard when native share throws on any platform', () async {
      String? copiedText;
      final service = ShareService(
        isWebOverride: false,
        nativeShare: ({required text, subject}) async {
          throw UnsupportedError('No share sheet on headless Linux');
        },
        clipboardWriter: (value) async {
          copiedText = value;
        },
      );

      final outcome = await service.shareText(text: 'Texto de divulgação');

      expect(outcome, ShareOutcome.copiedToClipboard);
      expect(copiedText, 'Texto de divulgação');
    });

    test('shareServiceProvider provides a ShareService instance', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(container.read(shareServiceProvider), isA<ShareService>());
    });

    test('buildShareParams disables mailToFallbackEnabled so Web falls back to clipboard', () {
      final params = ShareService.buildShareParams(
        text: 'DSM Conecta',
        subject: 'Convite',
      );
      expect(params.mailToFallbackEnabled, isFalse);
      expect(params.text, 'DSM Conecta');
      expect(params.subject, 'Convite');
    });
  });
}
