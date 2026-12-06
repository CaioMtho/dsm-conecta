import 'package:client/core/design_system/design_system.dart';
import 'package:client/core/network/api/api_exceptions.dart';
import 'package:client/core/network/mqtt/mqtt_config.dart';
import 'package:client/core/network/mqtt/mqtt_service.dart';
import 'package:client/core/privacy/consent_state.dart';
import 'package:client/core/telemetry/platform_source_detector.dart';
import 'package:client/core/telemetry/telemetry_dispatcher.dart';
import 'package:client/core/telemetry/telemetry_gatekeeper.dart';
import 'package:client/features/visitor_interactions/data/geolocation_service.dart';
import 'package:client/features/visitor_interactions/data/visitor_interaction_models.dart';
import 'package:client/features/visitor_interactions/data/visitor_interactions_repository.dart';
import 'package:client/features/visitor_interactions/presentation/event_checkin_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/fake_mqtt_transport_client.dart';

class _FakeCheckinRepository extends Fake
    implements VisitorInteractionsRepository {
  Object? qrError;
  Object? geoError;
  String? lastQrToken;
  double? lastLat;
  double? lastLon;

  @override
  Future<EventCheckinResult> checkInWithQrCode({
    required String eventId,
    required String sessionId,
    required String qrToken,
  }) async {
    lastQrToken = qrToken;
    if (qrError != null) throw qrError!;
    return EventCheckinResult(
      checkinId: 'chk-qr-1',
      eventId: eventId,
      sessionId: sessionId,
      method: 'qr_code',
      checkedInAt: DateTime.utc(2026, 12, 6, 18, 0),
    );
  }

  @override
  Future<EventCheckinResult> checkInWithGeolocation({
    required String eventId,
    required String sessionId,
    required double latitude,
    required double longitude,
  }) async {
    lastLat = latitude;
    lastLon = longitude;
    if (geoError != null) throw geoError!;
    return EventCheckinResult(
      checkinId: 'chk-geo-1',
      eventId: eventId,
      sessionId: sessionId,
      method: 'geolocation',
      distanceMeters: 42.0,
      checkedInAt: DateTime.utc(2026, 12, 6, 18, 5),
    );
  }
}

class _FakeGeolocationService implements GeolocationService {
  final Future<GeoCoordinates> Function() onRequest;
  int callCount = 0;

  _FakeGeolocationService(this.onRequest);

  @override
  Future<GeoCoordinates> requestAndGetCurrentPosition() {
    callCount++;
    return onRequest();
  }
}

void main() {
  group('EventCheckinSheet (RF10, RF11, RN03-RN05)', () {
    testWidgets('supports camera scanner mock and manual QR entry with telemetry emission', (tester) async {
      final repo = _FakeCheckinRepository();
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

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            visitorInteractionsRepositoryProvider.overrideWithValue(repo),
            telemetryGatekeeperProvider.overrideWithValue(gatekeeper),
            telemetryDispatcherProvider.overrideWithValue(dispatcher),
            qrCameraScannerOpenerProvider.overrideWithValue(
              (context) async => '{"qr_token": "DSM-SCAN-2026"}',
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const Scaffold(
              body: EventCheckinSheet(
                eventId: 'ev-1',
                eventTitle: 'Feira Tecnológica DSM',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Ler QR Code com Câmera'));
      await tester.pumpAndSettle();

      expect(repo.lastQrToken, 'DSM-SCAN-2026');
      expect(find.textContaining('Presença registrada'), findsOneWidget);
      expect(
        transport.lastPublishedTopic,
        TelemetryDispatcher.eventCheckinTopic,
      );
    });

    testWidgets('handles manual QR RN05 duplicate and RN03/RN04 geolocation errors + denied GPS fallback', (tester) async {
      final repo = _FakeCheckinRepository()
        ..qrError = const ConflictException()
        ..geoError = const ValidationException(
          statusCode: 422,
          code: 'outside_geofence',
          message: 'Fora do raio.',
          details: {'distance_meters': 210.0, 'max_distance_meters': 150.0},
        );

      var denyFirst = true;
      final geoService = _FakeGeolocationService(() async {
        if (denyFirst) {
          denyFirst = false;
          throw const GeoLocationException(
            outcome: GeoPermissionOutcome.denied,
            message: 'Permissão de localização recusada.',
          );
        }
        return const GeoCoordinates(latitude: -23.66, longitude: -46.72);
      });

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
            geolocationServiceProvider.overrideWithValue(geoService),
            telemetryGatekeeperProvider.overrideWithValue(rejectedGatekeeper),
            qrCameraScannerOpenerProvider.overrideWithValue(null),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const Scaffold(
              body: EventCheckinSheet(
                eventId: 'ev-1',
                eventTitle: 'Feira Tecnológica DSM',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(geoService.callCount, 0);

      await tester.enterText(
        find.byKey(const Key('checkin_qr_input')),
        'DSM-MANUAL-01',
      );
      await tester.tap(find.text('Confirmar Check-in por QR'));
      await tester.pumpAndSettle();
      expect(
        find.text('Presença já registrada nesta sessão para este evento.'),
        findsOneWidget,
      );

      await tester.tap(find.widgetWithText(FilterChip, 'Geolocalização'));
      await tester.pumpAndSettle();
      expect(geoService.callCount, 0);

      await tester.tap(find.text('Validar Localização e Registrar'));
      await tester.pumpAndSettle();
      expect(geoService.callCount, 1);
      expect(find.textContaining('Permissão de localização recusada'), findsOneWidget);

      await tester.tap(find.text('Validar Localização e Registrar'));
      await tester.pumpAndSettle();
      expect(repo.lastLat, -23.66);
      expect(find.textContaining('fora do raio permitido de 150 metros'), findsOneWidget);
      expect(find.textContaining('210 m'), findsOneWidget);

      repo.geoError = null;
      await tester.tap(find.text('Validar Localização e Registrar'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Presença registrada'), findsOneWidget);
      expect(find.textContaining('42 m'), findsOneWidget);
    });

    testWidgets('skips GPS collection when event has no coordinates and renders cleanly at 320px TextScaler 2.0', (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final repo = _FakeCheckinRepository();
      final geoService = _FakeGeolocationService(
        () async => const GeoCoordinates(latitude: -23.66, longitude: -46.72),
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
            geolocationServiceProvider.overrideWithValue(geoService),
            telemetryGatekeeperProvider.overrideWithValue(gatekeeper),
            qrCameraScannerOpenerProvider.overrideWithValue(null),
          ],
          child: MaterialApp(
            theme: AppTheme.dark(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(2.0),
              ),
              child: child!,
            ),
            home: const Scaffold(
              body: EventCheckinSheet(
                eventId: 'ev-no-geo',
                eventTitle: 'Palestra Online DSM',
                hasEventCoordinates: false,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(FilterChip, 'Geolocalização'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Usar QR Code'));
      await tester.tap(find.text('Usar QR Code'));
      await tester.pumpAndSettle();

      expect(geoService.callCount, 0);
      expect(find.byKey(const Key('checkin_qr_input')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
