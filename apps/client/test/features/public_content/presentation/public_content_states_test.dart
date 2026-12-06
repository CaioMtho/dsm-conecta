import 'dart:async';

import 'package:client/core/design_system/design_system.dart';
import 'package:client/core/network/api/api_exceptions.dart';
import 'package:client/core/network/mqtt/mqtt_config.dart';
import 'package:client/core/network/mqtt/mqtt_service.dart';
import 'package:client/core/privacy/consent_state.dart';
import 'package:client/core/share/share_service.dart';
import 'package:client/core/telemetry/platform_source_detector.dart';
import 'package:client/core/telemetry/telemetry_dispatcher.dart';
import 'package:client/core/telemetry/telemetry_gatekeeper.dart';
import 'package:client/features/public_content/presentation/widgets/public_content_states.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/fake_mqtt_transport_client.dart';

Widget _wrap(Widget child, {List<Override> overrides = const []}) {
  return ProviderScope(
    overrides: overrides,
    child: MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(body: child),
    ),
  );
}

void main() {
  group('Public content state widgets and helpers', () {
    testWidgets('PublicErrorView shows friendly offline message and invokes retry', (tester) async {
      var retried = false;
      await tester.pumpWidget(
        _wrap(
          PublicErrorView(
            error: const NetworkOfflineException(),
            onRetry: () => retried = true,
          ),
        ),
      );

      expect(find.textContaining('Sem conexão'), findsOneWidget);
      await tester.tap(find.text('Tentar novamente'));
      await tester.pump();
      expect(retried, isTrue);
    });

    testWidgets('PublicEmptyView renders title, message and optional action', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const PublicEmptyView(
            title: 'Nenhum projeto',
            message: 'Tente limpar os filtros.',
          ),
        ),
      );

      expect(find.text('Nenhum projeto'), findsOneWidget);
      expect(find.text('Tente limpar os filtros.'), findsOneWidget);
    });

    testWidgets('PublicNetworkImage renders accessible placeholder when URL is null or invalid', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const Column(
            children: [
              PublicNetworkImage(
                imageUrl: null,
                semanticLabel: 'Capa do projeto DSM',
                height: 120,
              ),
              PublicNetworkImage(
                imageUrl: 'http://invalid.example.test/broken.png',
                semanticLabel: 'Imagem quebrada',
                height: 120,
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.image_outlined), findsAtLeastNWidgets(1));
      expect(find.bySemanticsLabel('Capa do projeto DSM'), findsOneWidget);
    });

    test('formatLocalDateTime formats dd/MM/yyyy HH:mm deterministically', () {
      final local = DateTime(2026, 12, 6, 9, 5);
      expect(formatLocalDateTime(local), '06/12/2026 09:05');
    });

    testWidgets('sharePublicContent triggers ShareService and dispatches share telemetry', (tester) async {
      final transport = FakeMqttTransportClient();
      addTearDown(transport.dispose);
      final mqttService = MqttService(
        config: const MqttConfig(),
        transport: transport,
      );
      await mqttService.connect();

      String? sharedText;
      final shareService = ShareService(
        nativeShare: ({required text, subject}) async {
          sharedText = text;
        },
      );

      final dispatcher = TelemetryDispatcher(
        gatekeeper: const TelemetryGatekeeper(
          consent: ConsentState(
            status: ConsentStatus.accepted,
            telemetryAccepted: true,
            sensorsAccepted: false,
          ),
          sessionId: '550e8400-e29b-41d4-a716-446655440000',
        ),
        mqttService: mqttService,
        platformSourceDetector: const PlatformSourceDetector(),
      );

      await tester.pumpWidget(
        _wrap(
          Consumer(
            builder: (context, ref, _) => DsButton(
              label: 'Compartilhar',
              onPressed: () {
                unawaited(
                  sharePublicContent(
                    ref: ref,
                    context: context,
                    contentType: 'course',
                    text: 'Conheça o curso DSM!',
                    subject: 'DSM FATEC Zona Sul',
                  ),
                );
              },
            ),
          ),
          overrides: [
            shareServiceProvider.overrideWithValue(shareService),
            telemetryDispatcherProvider.overrideWithValue(dispatcher),
          ],
        ),
      );

      await tester.tap(find.text('Compartilhar'));
      await tester.pumpAndSettle();

      expect(sharedText, 'Conheça o curso DSM!');
      expect(transport.lastPublishedPayload, contains('"action":"share"'));
      expect(transport.lastPublishedPayload, contains('"content_type":"course"'));
    });
  });
}
