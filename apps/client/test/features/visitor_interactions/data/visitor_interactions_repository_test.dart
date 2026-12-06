import 'dart:convert';

import 'package:client/core/cache/content_cache_storage.dart';
import 'package:client/core/network/api/api_client.dart';
import 'package:client/core/network/api/api_exceptions.dart';
import 'package:client/core/network/mqtt/mqtt_config.dart';
import 'package:client/core/network/mqtt/mqtt_service.dart';
import 'package:client/core/privacy/consent_state.dart';
import 'package:client/core/telemetry/platform_source_detector.dart';
import 'package:client/core/telemetry/telemetry_dispatcher.dart';
import 'package:client/core/telemetry/telemetry_gatekeeper.dart';
import 'package:client/features/visitor_interactions/data/qr_token_parser.dart';
import 'package:client/features/visitor_interactions/data/visitor_interaction_models.dart';
import 'package:client/features/visitor_interactions/data/visitor_interactions_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/fake_mqtt_transport_client.dart';

class _FakeApiClient extends Fake implements ApiClient {
  final Map<String, Object?> getResponses = {};
  final Map<String, Object> getErrors = {};
  Object? postResponse;
  Object? postError;
  Object? deleteResponse;
  Object? deleteError;
  String? lastPostPath;
  Object? lastPostData;
  String? lastDeletePath;

  @override
  Future<dynamic> get(
    String path, {
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) async {
    final err = getErrors[path];
    if (err != null) throw err;
    return getResponses[path];
  }

  @override
  Future<dynamic> post(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) async {
    lastPostPath = path;
    lastPostData = data;
    if (postError != null) throw postError!;
    return postResponse;
  }

  @override
  Future<dynamic> delete(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) async {
    lastDeletePath = path;
    if (deleteError != null) throw deleteError!;
    return deleteResponse;
  }
}

void main() {
  group('extractQrToken', () {
    test('extracts raw token, JSON token and URL query param token', () {
      expect(extractQrToken('  DSM-2026-FEIRA-01  '), 'DSM-2026-FEIRA-01');
      expect(
        extractQrToken('{"qr_token": "DSM-JSON-99"}'),
        'DSM-JSON-99',
      );
      expect(
        extractQrToken('{"token": "DSM-JSON-ALT"}'),
        'DSM-JSON-ALT',
      );
      expect(
        extractQrToken(
          'https://dsm.fatec.sp.gov.br/eventos/123?qr_token=DSM-URL-42',
        ),
        'DSM-URL-42',
      );
      expect(
        extractQrToken('dsmconecta://checkin?token=DSM-DEEP-7'),
        'DSM-DEEP-7',
      );
      expect(extractQrToken('{"foo": "bar"}'), isNull);
      expect(extractQrToken('{"qr_token": "   "}'), isNull);
      expect(extractQrToken('https://dsm.fatec.sp.gov.br/eventos/123'), isNull);
      expect(extractQrToken('   '), isNull);
    });
  });

  group('mapCheckinErrorMessage', () {
    test('maps RN03, RN04, RN05, invalid QR token and offline errors clearly', () {
      expect(
        mapCheckinErrorMessage(const ConflictException()),
        'Presença já registrada nesta sessão para este evento.',
      );
      expect(
        mapCheckinErrorMessage(
          const ValidationException(
            statusCode: 400,
            code: 'invalid_qr_token',
            message: 'Código QR inválido.',
          ),
        ),
        contains('Código QR inválido'),
      );
      expect(
        mapCheckinErrorMessage(
          const ValidationException(
            statusCode: 422,
            code: 'event_outside_time_window',
            message: 'Fora do horário.',
          ),
        ),
        contains('horário oficial'),
      );
      expect(
        mapCheckinErrorMessage(
          const ValidationException(
            statusCode: 422,
            code: 'outside_geofence',
            message: 'Fora do raio.',
            details: {'distance_meters': 150.1, 'max_distance_meters': 150.0},
          ),
        ),
        allOf(contains('150'), contains('151')),
      );
      expect(
        mapCheckinErrorMessage(const NetworkOfflineException()),
        contains('Sem conexão'),
      );
    });
  });

  group('VisitorInteractionsRepository', () {
    late _FakeApiClient apiClient;
    late ContentCacheStorage cache;
    late VisitorInteractionsRepository repo;

    setUp(() {
      apiClient = _FakeApiClient();
      cache = ContentCacheStorage(
        clock: () => DateTime.utc(2026, 12, 6, 17, 0),
      );
      repo = VisitorInteractionsRepository(apiClient: apiClient, cache: cache);
    });

    test('fetches quiz questions online with Hive-safe fallback offline and submits quiz', () async {
      apiClient.getResponses['/api/v1/quiz/questions'] = [
        <dynamic, dynamic>{
          'id': 'q-1',
          'prompt': 'Qual atividade você prefere?',
          'display_order': 1,
          'options': [
            <dynamic, dynamic>{
              'id': 'opt-1',
              'label': 'Criar apps Flutter',
              'display_order': 1,
            },
            <dynamic, dynamic>{
              'id': 'opt-2',
              'label': 'Modelar bancos de dados',
              'display_order': 2,
            },
          ],
        },
      ];

      final online = await repo.getQuizQuestions();
      expect(online.isFromCache, isFalse);
      expect(online.data.single.options.length, 2);

      apiClient.getErrors['/api/v1/quiz/questions'] =
          const NetworkOfflineException();
      final offline = await repo.getQuizQuestions();
      expect(offline.isFromCache, isTrue);
      expect(offline.data.single.prompt, 'Qual atividade você prefere?');

      apiClient.postResponse = {
        'submission_id': 'sub-1',
        'session_id': '550e8400-e29b-41d4-a716-446655440000',
        'dominant_profile': 'fullstack',
        'profile_title': 'Desenvolvimento Full-Stack Multiplataforma',
        'profile_description': 'Perfil equilibrado.',
        'scores': {
          'frontend_mobile': 3,
          'backend_dados': 3,
          'infra_iot': 1,
          'fullstack': 5,
        },
        'percentages': {
          'frontend_mobile': 25.0,
          'backend_dados': 25.0,
          'infra_iot': 8.3,
          'fullstack': 41.7,
        },
        'disclaimer': 'Resultado meramente orientativo sem efeito no vestibular.',
        'submitted_at': '2026-12-06T17:10:00Z',
      };

      final result = await repo.submitQuiz(
        sessionId: '550e8400-e29b-41d4-a716-446655440000',
        answers: const [QuizAnswer(questionId: 'q-1', optionId: 'opt-1')],
      );
      expect(apiClient.lastPostPath, '/api/v1/quiz/submissions');
      expect(result.dominantProfile, 'fullstack');
      expect(result.disclaimer, contains('orientativo'));
    });

    test('submits QR and geolocation check-ins and manages session history and deletion', () async {
      apiClient.postResponse = {
        'checkin_id': 'chk-1',
        'event_id': 'ev-1',
        'session_id': '550e8400-e29b-41d4-a716-446655440000',
        'method': 'qr_code',
        'distance_meters': null,
        'checked_in_at': '2026-12-06T17:15:00Z',
      };
      final qrResult = await repo.checkInWithQrCode(
        eventId: 'ev-1',
        sessionId: '550e8400-e29b-41d4-a716-446655440000',
        qrToken: 'DSM-2026-FEIRA-01',
      );
      expect(apiClient.lastPostPath, '/api/v1/events/ev-1/check-in');
      expect(qrResult.method, 'qr_code');

      apiClient.postResponse = {
        'checkin_id': 'chk-2',
        'event_id': 'ev-1',
        'session_id': '550e8400-e29b-41d4-a716-446655440000',
        'method': 'geolocation',
        'distance_meters': 38.4,
        'checked_in_at': '2026-12-06T17:16:00Z',
      };
      final geoResult = await repo.checkInWithGeolocation(
        eventId: 'ev-1',
        sessionId: '550e8400-e29b-41d4-a716-446655440000',
        latitude: -23.66,
        longitude: -46.72,
      );
      expect(geoResult.distanceMeters, 38.4);

      apiClient.getResponses['/api/v1/sessions/550e8400-e29b-41d4-a716-446655440000/history'] = {
        'session_id': '550e8400-e29b-41d4-a716-446655440000',
        'telemetry_events': [
          {
            'event_id': 'tel-1',
            'timestamp': '2026-12-06T17:00:00Z',
            'source': 'app_web',
            'category': 'interacao_tela',
            'payload': {'screen_name': 'HomeScreen'},
          },
        ],
        'event_checkins': [
          {
            'checkin_id': 'chk-1',
            'event_id': 'ev-1',
            'event_title': 'Feira DSM',
            'method': 'qr_code',
            'checked_in_at': '2026-12-06T17:15:00Z',
          },
        ],
        'quiz_submissions': [
          {
            'submission_id': 'sub-1',
            'dominant_profile': 'fullstack',
            'percentages': {'fullstack': 41.7},
            'submitted_at': '2026-12-06T17:10:00Z',
          },
        ],
      };

      final history = await repo.getSessionHistory(
        '550e8400-e29b-41d4-a716-446655440000',
      );
      expect(history.totalInteractions, 3);
      expect(history.eventCheckins.single.eventTitle, 'Feira DSM');

      apiClient.deleteResponse = {
        'session_id': '550e8400-e29b-41d4-a716-446655440000',
        'deleted': {
          'telemetry_events': 1,
          'event_checkins': 1,
          'quiz_submissions': 1,
          'unlinked_contact_messages': 0,
        },
      };
      final deleted = await repo.deleteSession(
        '550e8400-e29b-41d4-a716-446655440000',
      );
      expect(
        apiClient.lastDeletePath,
        '/api/v1/sessions/550e8400-e29b-41d4-a716-446655440000',
      );
      expect(deleted.totalDeleted, 3);
    });
  });

  group('TelemetryDispatcher quiz & check-in events', () {
    test('emits questionario_vocacional and presenca_evento only with consent', () async {
      final transport = FakeMqttTransportClient();
      addTearDown(transport.dispose);
      final mqttService = MqttService(
        config: const MqttConfig(),
        transport: transport,
      );
      await mqttService.connect();

      final blocked = TelemetryDispatcher(
        gatekeeper: const TelemetryGatekeeper(
          consent: ConsentState(
            status: ConsentStatus.rejected,
            telemetryAccepted: false,
            sensorsAccepted: false,
          ),
          sessionId: null,
        ),
        mqttService: mqttService,
        platformSourceDetector: const PlatformSourceDetector(),
      );

      expect(
        await blocked.dispatchQuizResponse(
          submissionId: 'sub-1',
          dominantProfile: 'fullstack',
          percentages: const {'fullstack': 50.0},
        ),
        isFalse,
      );
      expect(
        await blocked.dispatchEventCheckin(
          checkinId: 'chk-1',
          eventId: 'ev-1',
          method: 'qr_code',
        ),
        isFalse,
      );

      final allowed = TelemetryDispatcher(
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

      expect(
        await allowed.dispatchQuizResponse(
          submissionId: 'sub-1',
          dominantProfile: 'fullstack',
          percentages: const {'fullstack': 50.0},
        ),
        isTrue,
      );
      expect(transport.lastPublishedTopic, TelemetryDispatcher.quizResponseTopic);
      final quizDecoded =
          jsonDecode(transport.lastPublishedPayload!) as Map<String, dynamic>;
      expect(quizDecoded['category'], 'questionario_vocacional');

      expect(
        await allowed.dispatchEventCheckin(
          checkinId: 'chk-1',
          eventId: 'ev-1',
          method: 'geolocation',
          distanceMeters: 25.0,
        ),
        isTrue,
      );
      expect(
        transport.lastPublishedTopic,
        TelemetryDispatcher.eventCheckinTopic,
      );
      final checkinDecoded =
          jsonDecode(transport.lastPublishedPayload!) as Map<String, dynamic>;
      expect(checkinDecoded['category'], 'presenca_evento');
      expect(
        (checkinDecoded['payload'] as Map<String, dynamic>)['distance_meters'],
        25.0,
      );
    });
  });
}
