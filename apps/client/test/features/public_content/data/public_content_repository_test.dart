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
import 'package:client/features/public_content/data/public_content_models.dart';
import 'package:client/features/public_content/data/public_content_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/fake_mqtt_transport_client.dart';

class _FakeApiClient extends Fake implements ApiClient {
  final Map<String, Object?> getResponses = {};
  final Map<String, Object> getErrors = {};
  Map<String, dynamic>? lastQueryParameters;
  String? lastPostPath;
  Object? lastPostData;
  Object? postResponse;
  Object? postError;

  @override
  Future<dynamic> get(
    String path, {
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) async {
    lastQueryParameters = queryParameters;
    final error = getErrors[path];
    if (error != null) {
      throw error;
    }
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
    if (postError != null) {
      throw postError!;
    }
    return postResponse;
  }
}

void main() {
  group('PublicContentModels & PublicContentRepository', () {
    late _FakeApiClient apiClient;
    late ContentCacheStorage cache;
    late PublicContentRepository repo;

    setUp(() {
      apiClient = _FakeApiClient();
      cache = ContentCacheStorage(
        clock: () => DateTime.utc(2026, 12, 6, 16, 0),
      );
      repo = PublicContentRepository(apiClient: apiClient, cache: cache);
    });

    test('fetches course info online and falls back to cache when offline', () async {
      apiClient.getResponses['/api/v1/course'] = {
        'id': '550e8400-e29b-41d4-a716-446655440001',
        'slug': 'dsm-fatec-zs',
        'title': 'Desenvolvimento de Software Multiplataforma',
        'summary': 'Formação focada em Web, Mobile e Nuvem.',
        'graduate_profile': 'Desenvolvedor full-stack multiplataforma.',
        'duration_semesters': 6,
        'shifts': ['Matutino', 'Noturno'],
        'admission_forms': ['Vestibular Fatec', 'Provão Paulista'],
        'created_at': '2026-11-22T20:00:00Z',
        'updated_at': '2026-11-22T20:00:00Z',
      };

      final online = await repo.getCourseInfo();
      expect(online.isFromCache, isFalse);
      expect(online.data.title, 'Desenvolvimento de Software Multiplataforma');
      expect(online.data.durationSemesters, 6);
      expect(online.data.shifts, ['Matutino', 'Noturno']);

      apiClient.getErrors['/api/v1/course'] = const NetworkOfflineException();
      final offline = await repo.getCourseInfo();
      expect(offline.isFromCache, isTrue);
      expect(offline.data.slug, 'dsm-fatec-zs');
    });

    test('fetches curriculum, projects, project detail, testimonials, events, event detail and faqs', () async {
      apiClient.getResponses['/api/v1/curriculum'] = {
        'items': [
          {
            'id': 'sub-1',
            'code': 'DSM101',
            'name': 'Algoritmos',
            'semester': 1,
            'workload_hours': 80,
            'description': 'Lógica de programação.',
            'created_at': '2026-11-22T20:00:00Z',
            'updated_at': '2026-11-22T20:00:00Z',
          },
        ],
        'total': 1,
        'limit': 100,
        'offset': 0,
      };

      final curriculum = await repo.listCurriculum(semester: 1);
      expect(curriculum.data.items.single.code, 'DSM101');
      expect(apiClient.lastQueryParameters?['semester'], 1);

      apiClient.getResponses['/api/v1/projects'] = {
        'items': [
          {
            'id': 'proj-1',
            'title': 'DSM Conecta',
            'summary': 'App institucional',
            'description': 'Detalhes completos',
            'image_url': null,
            'technologies': ['Flutter', 'FastAPI'],
            'semester_label': '4º Semestre',
            'authors': ['Equipe DSM'],
            'repository_url': null,
            'created_at': '2026-11-22T20:00:00Z',
            'updated_at': '2026-11-22T20:00:00Z',
          },
        ],
        'total': 1,
        'limit': 20,
        'offset': 0,
      };
      final projects = await repo.listProjects(technology: 'Flutter');
      expect(projects.data.items.single.title, 'DSM Conecta');
      expect(apiClient.lastQueryParameters?['technology'], 'Flutter');

      apiClient.getResponses['/api/v1/projects/proj-1'] =
          (apiClient.getResponses['/api/v1/projects']! as Map<String, dynamic>)['items'][0];
      final detail = await repo.getProjectDetail('proj-1');
      expect(detail.data.id, 'proj-1');

      apiClient.getResponses['/api/v1/testimonials'] = {
        'items': [
          {
            'id': 'test-1',
            'author_name': 'Ana Silva',
            'author_role': 'egresso',
            'graduation_year': 2025,
            'quote': 'Excelente formação prática.',
            'photo_url': null,
            'created_at': '2026-11-22T20:00:00Z',
            'updated_at': '2026-11-22T20:00:00Z',
          },
        ],
        'total': 1,
        'limit': 20,
        'offset': 0,
      };
      final testimonials = await repo.listTestimonials(authorRole: 'egresso');
      expect(testimonials.data.items.single.authorName, 'Ana Silva');
      expect(apiClient.lastQueryParameters?['author_role'], 'egresso');

      apiClient.getResponses['/api/v1/events'] = {
        'items': [
          {
            'id': 'ev-1',
            'title': 'Vestibular FATEC',
            'description': 'Inscrições abertas.',
            'event_type': 'vestibular',
            'location_name': 'FATEC Zona Sul',
            'latitude': null,
            'longitude': null,
            'starts_at': '2026-12-10T14:00:00Z',
            'ends_at': '2026-12-10T18:00:00Z',
            'created_at': '2026-11-22T20:00:00Z',
            'updated_at': '2026-11-22T20:00:00Z',
          },
        ],
        'total': 1,
        'limit': 20,
        'offset': 0,
      };
      final events = await repo.listEvents(
        upcoming: true,
        eventType: 'vestibular',
      );
      expect(events.data.items.single.eventType, 'vestibular');
      expect(apiClient.lastQueryParameters?['upcoming'], true);
      expect(apiClient.lastQueryParameters?['event_type'], 'vestibular');

      apiClient.getResponses['/api/v1/events/ev-1'] =
          (apiClient.getResponses['/api/v1/events']! as Map<String, dynamic>)['items'][0];
      final eventDetail = await repo.getEventDetail('ev-1');
      expect(eventDetail.data.title, 'Vestibular FATEC');

      apiClient.getResponses['/api/v1/faqs'] = {
        'items': [
          {
            'id': 'faq-1',
            'question': 'O curso é gratuito?',
            'answer': 'Sim, 100% gratuito.',
            'display_order': 1,
            'created_at': '2026-11-22T20:00:00Z',
            'updated_at': '2026-11-22T20:00:00Z',
          },
        ],
        'total': 1,
        'limit': 50,
        'offset': 0,
      };
      final faqs = await repo.listFaqs();
      expect(faqs.data.items.single.question, 'O curso é gratuito?');
    });

    test('submits contact message online and propagates NetworkOfflineException when offline', () async {
      apiClient.postResponse = {
        'id': 'msg-123',
        'created_at': '2026-12-06T16:10:00Z',
        'status': 'received',
      };

      const payload = ContactMessagePayload(
        sessionId: '550e8400-e29b-41d4-a716-446655440000',
        senderName: 'Maria',
        senderEmail: 'maria@example.com',
        subject: 'Turno noturno',
        message: 'Gostaria de saber os horários do curso DSM.',
      );

      final receipt = await repo.submitContactMessage(payload);
      expect(receipt.id, 'msg-123');
      expect(receipt.status, 'received');
      expect(apiClient.lastPostPath, '/api/v1/contact-messages');
      expect(apiClient.lastPostData, payload.toJson());

      apiClient.postError = const NetworkOfflineException();
      await expectLater(
        () => repo.submitContactMessage(payload),
        throwsA(isA<NetworkOfflineException>()),
      );
    });

    test('parses Hive Map<dynamic, dynamic> entries and null optional fields safely', () async {
      final rawProject = <dynamic, dynamic>{
        'id': 'proj-null',
        'title': 'Projeto Minimalista',
        'summary': 'Resumo',
        'description': 'Descrição',
        'image_url': null,
        'technologies': null,
        'semester_label': '',
        'authors': <dynamic>[],
        'repository_url': '   ',
      };
      final parsedProject = ProjectItem.fromJson(rawProject);
      expect(parsedProject.imageUrl, isNull);
      expect(parsedProject.technologies, isEmpty);
      expect(parsedProject.semesterLabel, isNull);
      expect(parsedProject.authors, isEmpty);
      expect(parsedProject.repositoryUrl, isNull);

      final rawTestimonial = <dynamic, dynamic>{
        'id': 't-null',
        'author_name': 'Carlos',
        'author_role': 'estudante',
        'graduation_year': null,
        'quote': 'Ótimo curso.',
        'photo_url': '',
      };
      final parsedTestimonial = TestimonialItem.fromJson(rawTestimonial);
      expect(parsedTestimonial.graduationYear, isNull);
      expect(parsedTestimonial.photoUrl, isNull);

      final parsedSubject = CurriculumSubject.fromJson(<dynamic, dynamic>{
        'id': 'sub-dyn',
        'code': 'DSM102',
        'name': 'Engenharia de Software',
        'semester': 1,
        'workload_hours': 80,
        'description': 'Processos ágeis.',
      });
      expect(parsedSubject.code, 'DSM102');

      final parsedFaq = FaqItem.fromJson(<dynamic, dynamic>{
        'id': 'faq-dyn',
        'question': 'Tem estágio?',
        'answer': 'Sim, a partir do 1º semestre.',
        'display_order': 3,
      });
      expect(parsedFaq.displayOrder, 3);

      final rawEvent = <dynamic, dynamic>{
        'id': 'e-null',
        'title': 'Palestra',
        'description': 'Sobre Flutter',
        'event_type': 'palestra',
        'location_name': 'Auditório',
        'latitude': null,
        'longitude': null,
        'starts_at': '2026-12-12T10:00:00Z',
        'ends_at': null,
      };
      final parsedEvent = EventItem.fromJson(rawEvent);
      expect(parsedEvent.latitude, isNull);
      expect(parsedEvent.longitude, isNull);
      expect(parsedEvent.endsAt, isNull);
    });

    test('falls back to cached unfiltered lists for filters and details when offline', () async {
      apiClient.getResponses['/api/v1/curriculum'] = {
        'items': [
          {
            'id': 'sub-1',
            'code': 'DSM101',
            'name': 'Algoritmos',
            'semester': 1,
            'workload_hours': 80,
            'description': 'Lógica.',
          },
          {
            'id': 'sub-2',
            'code': 'DSM201',
            'name': 'Web II',
            'semester': 2,
            'workload_hours': 80,
            'description': 'APIs.',
          },
        ],
        'total': 2,
        'limit': 100,
        'offset': 0,
      };
      apiClient.getResponses['/api/v1/projects'] = {
        'items': [
          {
            'id': 'proj-1',
            'title': 'DSM Conecta',
            'summary': 'App',
            'description': 'Detalhes',
            'technologies': ['Flutter'],
            'authors': ['Equipe'],
          },
        ],
        'total': 1,
        'limit': 20,
        'offset': 0,
      };
      apiClient.getResponses['/api/v1/testimonials'] = {
        'items': [
          {
            'id': 't-1',
            'author_name': 'Ana',
            'author_role': 'egresso',
            'quote': 'Ótimo!',
          },
        ],
        'total': 1,
        'limit': 20,
        'offset': 0,
      };
      apiClient.getResponses['/api/v1/events'] = {
        'items': [
          {
            'id': 'ev-1',
            'title': 'Feira DSM',
            'description': 'Exposição',
            'event_type': 'feira',
            'location_name': 'Fatec',
            'starts_at': '2026-12-20T14:00:00Z',
            'ends_at': '2026-12-20T18:00:00Z',
          },
        ],
        'total': 1,
        'limit': 20,
        'offset': 0,
      };

      await repo.listCurriculum();
      await repo.listProjects();
      await repo.listTestimonials();
      await repo.listEvents();

      apiClient.getErrors['/api/v1/curriculum'] = const NetworkOfflineException();
      apiClient.getErrors['/api/v1/projects'] = const NetworkOfflineException();
      apiClient.getErrors['/api/v1/projects/proj-1'] =
          const NetworkOfflineException();
      apiClient.getErrors['/api/v1/testimonials'] =
          const NetworkOfflineException();
      apiClient.getErrors['/api/v1/events'] = const NetworkOfflineException();
      apiClient.getErrors['/api/v1/events/ev-1'] =
          const NetworkOfflineException();

      final sem2 = await repo.listCurriculum(semester: 2);
      expect(sem2.isFromCache, isTrue);
      expect(sem2.data.items.single.code, 'DSM201');

      final flutterProjects = await repo.listProjects(technology: 'flutter');
      expect(flutterProjects.isFromCache, isTrue);
      expect(flutterProjects.data.items.single.id, 'proj-1');

      final projDetail = await repo.getProjectDetail('proj-1');
      expect(projDetail.isFromCache, isTrue);
      expect(projDetail.data.title, 'DSM Conecta');

      final egressos = await repo.listTestimonials(authorRole: 'egresso');
      expect(egressos.isFromCache, isTrue);
      expect(egressos.data.items.single.authorName, 'Ana');

      final feiraEvents = await repo.listEvents(eventType: 'feira');
      expect(feiraEvents.isFromCache, isTrue);
      expect(feiraEvents.data.items.single.id, 'ev-1');

      final evDetail = await repo.getEventDetail('ev-1');
      expect(evDetail.isFromCache, isTrue);
      expect(evDetail.data.title, 'Feira DSM');
    });
  });

  group('TelemetryDispatcher.dispatchShareInteraction', () {
    test('emits share interaction telemetry only when consent is granted', () async {
      final transport = FakeMqttTransportClient();
      addTearDown(transport.dispose);
      final mqttService = MqttService(
        config: const MqttConfig(),
        transport: transport,
      );
      await mqttService.connect();

      final blockedDispatcher = TelemetryDispatcher(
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

      final blocked = await blockedDispatcher.dispatchShareInteraction(
        contentType: 'project',
        contentId: 'proj-1',
        outcome: 'shared',
      );
      expect(blocked, isFalse);
      expect(transport.lastPublishedPayload, isNull);

      final allowedDispatcher = TelemetryDispatcher(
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

      final sent = await allowedDispatcher.dispatchShareInteraction(
        contentType: 'project',
        contentId: 'proj-1',
        outcome: 'shared',
      );
      expect(sent, isTrue);
      final decoded =
          jsonDecode(transport.lastPublishedPayload!) as Map<String, dynamic>;
      expect(decoded['category'], 'interacao_tela');
      final payload = decoded['payload'] as Map<String, dynamic>;
      expect(payload['action'], 'share');
      expect(payload['content_type'], 'project');
      expect(payload['content_id'], 'proj-1');
    });
  });
}
