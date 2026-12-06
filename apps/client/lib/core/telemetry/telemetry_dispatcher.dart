import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../network/mqtt/mqtt_service.dart';
import 'buffer/telemetry_buffer_service.dart';
import 'buffer/telemetry_sync_worker.dart';
import 'platform_source_detector.dart';
import 'telemetry_event_model.dart';
import 'telemetry_gatekeeper.dart';

final platformSourceDetectorProvider = Provider<PlatformSourceDetector>((ref) {
  return const PlatformSourceDetector();
});

final telemetryDispatcherProvider = Provider<TelemetryDispatcher>((ref) {
  final gatekeeper = ref.watch(telemetryGatekeeperProvider);
  final mqttService = ref.watch(mqttServiceProvider);
  final detector = ref.watch(platformSourceDetectorProvider);
  final bufferService = ref.watch(telemetryBufferServiceProvider);
  final syncWorker = ref.watch(telemetrySyncWorkerProvider);
  return TelemetryDispatcher(
    gatekeeper: gatekeeper,
    mqttService: mqttService,
    platformSourceDetector: detector,
    bufferService: bufferService,
    syncWorker: syncWorker,
  );
});

class TelemetryDispatcher {
  static const String screenInteractionTopic = 'dsm/prod/app/interacao/tela';
  static const String quizResponseTopic = 'dsm/prod/app/quiz/resposta';
  static const String eventCheckinTopic = 'dsm/prod/app/presenca/evento';

  final TelemetryGatekeeper gatekeeper;
  final MqttService mqttService;
  final PlatformSourceDetector platformSourceDetector;
  final TelemetryBufferService? bufferService;
  final TelemetrySyncWorker? syncWorker;
  final Uuid uuid;

  TelemetryDispatcher({
    required this.gatekeeper,
    required this.mqttService,
    required this.platformSourceDetector,
    this.bufferService,
    this.syncWorker,
    this.uuid = const Uuid(),
  });

  Future<bool> dispatchScreenInteraction({
    required String screenName,
    required double durationSeconds,
  }) {
    return _dispatchEvent(
      topic: screenInteractionTopic,
      category: 'interacao_tela',
      payload: {
        'screen_name': screenName,
        'duration_seconds': durationSeconds,
      },
    );
  }

  Future<bool> dispatchShareInteraction({
    required String contentType,
    String? contentId,
    required String outcome,
  }) {
    return _dispatchEvent(
      topic: screenInteractionTopic,
      category: 'interacao_tela',
      payload: {
        'action': 'share',
        'content_type': contentType,
        if (contentId != null && contentId.isNotEmpty) 'content_id': contentId,
        'outcome': outcome,
      },
    );
  }

  Future<bool> dispatchQuizResponse({
    required String submissionId,
    required String dominantProfile,
    required Map<String, double> percentages,
  }) {
    return _dispatchEvent(
      topic: quizResponseTopic,
      category: 'questionario_vocacional',
      payload: {
        'submission_id': submissionId,
        'dominant_profile': dominantProfile,
        'percentages': percentages,
      },
    );
  }

  Future<bool> dispatchEventCheckin({
    required String checkinId,
    required String eventId,
    required String method,
    double? distanceMeters,
  }) {
    return _dispatchEvent(
      topic: eventCheckinTopic,
      category: 'presenca_evento',
      payload: {
        'checkin_id': checkinId,
        'event_id': eventId,
        'method': method,
        'distance_meters': ?distanceMeters,
      },
    );
  }

  Future<bool> _dispatchEvent({
    required String topic,
    required String category,
    required Map<String, dynamic> payload,
  }) async {
    if (!gatekeeper.canEmitTelemetry()) {
      return false;
    }

    final sessionId = gatekeeper.currentSessionId;
    if (sessionId == null || sessionId.isEmpty) {
      return false;
    }

    final event = TelemetryEventModel(
      schemaVersion: '1.0',
      timestamp: DateTime.now().toUtc(),
      eventId: uuid.v4(),
      sessionId: sessionId,
      source: platformSourceDetector.detect(),
      category: category,
      payload: payload,
    );

    if (bufferService != null) {
      await bufferService!.enqueue(
        topic: topic,
        payload: event.toMap(),
      );
      await syncWorker?.syncPending();
    } else {
      mqttService.publish(
        topic: topic,
        payload: event.toJson(),
      );
    }

    return true;
  }
}
