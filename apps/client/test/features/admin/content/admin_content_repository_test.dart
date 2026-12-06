import 'dart:convert';
import 'dart:typed_data';

import 'package:client/core/design_system/components/ds_badge.dart';
import 'package:client/core/network/api/api_client.dart';
import 'package:client/core/network/api/api_config.dart';
import 'package:client/core/network/api/api_exceptions.dart';
import 'package:client/features/admin/auth/admin_user.dart';
import 'package:client/features/admin/content/admin_content_models.dart';
import 'package:client/features/admin/content/admin_content_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

typedef _AdapterHandler = Future<ResponseBody> Function(RequestOptions options);

class _RecordedRequest {
  final String method;
  final String path;
  final Map<String, dynamic> queryParameters;
  final Object? data;

  _RecordedRequest({
    required this.method,
    required this.path,
    required this.queryParameters,
    required this.data,
  });

  Map<String, dynamic> get jsonBody =>
      Map<String, dynamic>.from(data! as Map);
}

class _FakeHttpClientAdapter implements HttpClientAdapter {
  _AdapterHandler handler;
  final List<_RecordedRequest> requests = <_RecordedRequest>[];

  _FakeHttpClientAdapter(this.handler);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(
      _RecordedRequest(
        method: options.method,
        path: options.path,
        queryParameters: Map<String, dynamic>.from(options.queryParameters),
        data: options.data,
      ),
    );
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonResponse(int statusCode, Object? body) {
  return ResponseBody.fromString(
    body == null ? '' : jsonEncode(body),
    statusCode,
    headers: {
      Headers.contentTypeHeader: ['application/json; charset=utf-8'],
    },
  );
}

Map<String, dynamic> _auditJson({
  String? createdBy = 'user-1',
  String? approvedBy = 'coord-1',
  String? approvedAt = '2026-11-22T21:00:00Z',
}) {
  return <String, dynamic>{
    'created_by': createdBy,
    'approved_by': approvedBy,
    'approved_at': approvedAt,
    'created_at': '2026-11-22T20:00:00Z',
    'updated_at': '2026-11-22T21:00:00Z',
  };
}

Map<String, dynamic> _courseJson({
  String id = 'course-1',
  String status = 'publicado',
}) {
  return <String, dynamic>{
    'id': id,
    'status': status,
    ..._auditJson(),
    'slug': 'dsm-fatec-franca',
    'title': 'Desenvolvimento de Software Multiplataforma',
    'summary': 'Curso superior de tecnologia.',
    'graduate_profile': 'Profissional full-stack.',
    'duration_semesters': 6,
    'shifts': ['Noturno'],
    'admission_forms': ['Vestibular Fatec', 'Provão Paulista'],
  };
}

Map<String, dynamic> _curriculumJson({
  String id = 'subj-1',
  String status = 'pendente_aprovacao',
}) {
  return <String, dynamic>{
    'id': id,
    'status': status,
    ..._auditJson(approvedBy: null, approvedAt: null),
    'code': 'DSM101',
    'name': 'Algoritmos e Lógica de Programação',
    'semester': 1,
    'workload_hours': 80,
    'description': 'Fundamentos de lógica.',
  };
}

Map<String, dynamic> _projectJson({
  String id = 'proj-1',
  String status = 'publicado',
}) {
  return <String, dynamic>{
    'id': id,
    'status': status,
    ..._auditJson(),
    'title': 'DSM Conecta',
    'summary': 'Plataforma interativa do curso.',
    'description': 'App Flutter + Gateway FastAPI.',
    'image_url': 'https://cdn.example.com/dsm.png',
    'technologies': ['Flutter', 'FastAPI'],
    'semester_label': '4º Semestre',
    'authors': ['Equipe DSM'],
    'repository_url': 'https://github.com/CaioMtho/dsm-conecta',
  };
}

Map<String, dynamic> _testimonialJson({
  String id = 'test-1',
  String status = 'rascunho',
}) {
  return <String, dynamic>{
    'id': id,
    'status': status,
    ..._auditJson(approvedBy: null, approvedAt: null),
    'author_name': 'Ana Silva',
    'author_role': 'egresso',
    'graduation_year': 2025,
    'quote': 'Excelente formação prática.',
    'photo_url': 'https://cdn.example.com/ana.jpg',
  };
}

Map<String, dynamic> _eventJson({
  String id = 'event-1',
  String status = 'publicado',
}) {
  return <String, dynamic>{
    'id': id,
    'status': status,
    ..._auditJson(),
    'title': 'Feira de Tecnologia DSM',
    'description': 'Exposição de projetos.',
    'event_type': 'feira',
    'location_name': 'Auditório Principal',
    'latitude': -20.5386,
    'longitude': -47.4008,
    'starts_at': '2026-11-22T14:00:00Z',
    'ends_at': '2026-11-22T18:00:00Z',
    'qr_token': 'DSM-2026-FEIRA-01',
  };
}

Map<String, dynamic> _faqJson({
  String id = 'faq-1',
  String status = 'publicado',
}) {
  return <String, dynamic>{
    'id': id,
    'status': status,
    ..._auditJson(),
    'question': 'O curso DSM é gratuito?',
    'answer': 'Sim, 100% gratuito.',
    'display_order': 1,
  };
}

Map<String, dynamic> _quizQuestionJson({
  String id = 'quiz-1',
  String status = 'pendente_aprovacao',
}) {
  return <String, dynamic>{
    'id': id,
    'status': status,
    ..._auditJson(approvedBy: null, approvedAt: null),
    'prompt': 'Qual atividade você prefere?',
    'display_order': 1,
    'options': [
      {
        'id': 'opt-1',
        'label': 'Interfaces web e mobile',
        'display_order': 1,
        'weight_frontend_mobile': 3,
        'weight_backend_dados': 0,
        'weight_infra_iot': 0,
        'weight_fullstack': 1,
      },
      {
        'id': 'opt-2',
        'label': 'APIs e bancos de dados',
        'display_order': 2,
        'weight_frontend_mobile': 0,
        'weight_backend_dados': 3,
        'weight_infra_iot': 1,
        'weight_fullstack': 1,
      },
    ],
  };
}

Map<String, dynamic> _contactMessageJson({
  String id = 'msg-1',
  bool isResolved = false,
}) {
  return <String, dynamic>{
    'id': id,
    'session_id': 'sess-1',
    'sender_name': 'João Visitante',
    'sender_email': 'joao@example.com',
    'subject': 'Vestibular',
    'message': 'Quando abrem as inscrições?',
    'is_resolved': isResolved,
    'resolved_by': isResolved ? 'coord-1' : null,
    'resolved_at': isResolved ? '2026-11-22T22:00:00Z' : null,
    'created_at': '2026-11-22T20:00:00Z',
  };
}

Map<String, dynamic> _managedUserJson({
  String id = 'usr-1',
  String role = 'editor',
  bool isActive = true,
}) {
  return <String, dynamic>{
    'id': id,
    'email': 'editor@fatec.sp.gov.br',
    'name': 'Editor DSM',
    'role': role,
    'is_active': isActive,
    'created_at': '2026-11-22T20:00:00Z',
    'updated_at': '2026-11-22T20:00:00Z',
  };
}

void main() {
  group('Enums & Models', () {
    test('ContentStatus maps apiValue, label, badgeTone and fromApi', () {
      expect(ContentStatus.rascunho.apiValue, 'rascunho');
      expect(ContentStatus.rascunho.label, 'Rascunho');
      expect(ContentStatus.rascunho.badgeTone, DsBadgeTone.neutral);

      expect(ContentStatus.pendenteAprovacao.apiValue, 'pendente_aprovacao');
      expect(
        ContentStatus.pendenteAprovacao.label,
        'Pendente de Aprovação',
      );
      expect(ContentStatus.pendenteAprovacao.badgeTone, DsBadgeTone.warning);

      expect(ContentStatus.publicado.apiValue, 'publicado');
      expect(ContentStatus.publicado.label, 'Publicado');
      expect(ContentStatus.publicado.badgeTone, DsBadgeTone.success);

      expect(ContentStatus.arquivado.apiValue, 'arquivado');
      expect(ContentStatus.arquivado.label, 'Arquivado');
      expect(
        ContentStatus.arquivado.badgeTone,
        anyOf(DsBadgeTone.info, DsBadgeTone.neutral),
      );

      expect(
        ContentStatus.fromApi(' pendente_aprovacao '),
        ContentStatus.pendenteAprovacao,
      );
      expect(
        () => ContentStatus.fromApi('desconhecido'),
        throwsFormatException,
      );
    });

    test('AdminContentResource exposes exact Gateway paths and labels', () {
      expect(AdminContentResource.course.apiPath, '/api/v1/admin/course');
      expect(
        AdminContentResource.curriculum.apiPath,
        '/api/v1/admin/curriculum',
      );
      expect(AdminContentResource.projects.apiPath, '/api/v1/admin/projects');
      expect(
        AdminContentResource.testimonials.apiPath,
        '/api/v1/admin/testimonials',
      );
      expect(AdminContentResource.events.apiPath, '/api/v1/admin/events');
      expect(AdminContentResource.faqs.apiPath, '/api/v1/admin/faqs');
      expect(
        AdminContentResource.quizQuestions.apiPath,
        '/api/v1/admin/quiz/questions',
      );

      for (final resource in AdminContentResource.values) {
        expect(resource.label, isNotEmpty);
        expect(resource.shortLabel, isNotEmpty);
      }
    });

    test('TestimonialAuthorRole and AdminEventType map values and labels', () {
      expect(
        TestimonialAuthorRole.fromApi('estudante'),
        TestimonialAuthorRole.estudante,
      );
      expect(
        TestimonialAuthorRole.fromApi('egresso'),
        TestimonialAuthorRole.egresso,
      );
      expect(TestimonialAuthorRole.estudante.label, isNotEmpty);
      expect(TestimonialAuthorRole.egresso.label, isNotEmpty);
      expect(
        () => TestimonialAuthorRole.fromApi('visitante'),
        throwsFormatException,
      );

      for (final type in AdminEventType.values) {
        expect(AdminEventType.fromApi(type.apiValue), type);
        expect(type.label, isNotEmpty);
      }
      expect(() => AdminEventType.fromApi('invalid'), throwsFormatException);
    });

    test('AdminPage computes hasPrevious and hasNext accurately', () {
      const firstPage = AdminPage<int>(
        items: [1, 2],
        total: 5,
        limit: 2,
        offset: 0,
      );
      expect(firstPage.hasPrevious, isFalse);
      expect(firstPage.hasNext, isTrue);

      const middlePage = AdminPage<int>(
        items: [3, 4],
        total: 5,
        limit: 2,
        offset: 2,
      );
      expect(middlePage.hasPrevious, isTrue);
      expect(middlePage.hasNext, isTrue);

      const lastPage = AdminPage<int>(
        items: [5],
        total: 5,
        limit: 2,
        offset: 4,
      );
      expect(lastPage.hasPrevious, isTrue);
      expect(lastPage.hasNext, isFalse);
    });

    test('AdminQuizOption calculates totalWeight and serializes without id', () {
      final option = AdminQuizOption.fromJson({
        'id': 'opt-1',
        'label': 'Full-stack',
        'display_order': 1,
        'weight_frontend_mobile': 2,
        'weight_backend_dados': 1,
        'weight_infra_iot': 0,
        'weight_fullstack': 3,
      });

      expect(option.id, 'opt-1');
      expect(option.totalWeight, 6);
      expect(option.toJson(), {
        'label': 'Full-stack',
        'display_order': 1,
        'weight_frontend_mobile': 2,
        'weight_backend_dados': 1,
        'weight_infra_iot': 0,
        'weight_fullstack': 3,
      });
    });

    test('AdminEvent serializes UTC ISO-8601 dates, omits empty qr_token, never sends radius_meters', () {
      final localStart = DateTime(2026, 11, 22, 11, 0);
      final localEnd = DateTime(2026, 11, 22, 15, 0);
      final withoutToken = AdminEvent(
        id: 'evt-1',
        status: ContentStatus.rascunho,
        audit: AdminAuditFields.empty(),
        title: 'Palestra IA',
        description: 'Sobre IA aplicada.',
        eventType: AdminEventType.palestra,
        locationName: 'Sala 10',
        latitude: -20.5,
        longitude: -47.4,
        startsAt: localStart,
        endsAt: localEnd,
        qrToken: '   ',
      );

      final createJson = withoutToken.toCreateJson(
        status: ContentStatus.pendenteAprovacao,
      );
      expect(createJson['starts_at'], localStart.toUtc().toIso8601String());
      expect(createJson['ends_at'], localEnd.toUtc().toIso8601String());
      expect(createJson['status'], 'pendente_aprovacao');
      expect(createJson.containsKey('radius_meters'), isFalse);
      expect(createJson['qr_token'], isNull);

      final withToken = AdminEvent.fromJson(_eventJson());
      final updateJson = withToken.toUpdateJson();
      expect(updateJson['qr_token'], 'DSM-2026-FEIRA-01');
      expect(updateJson.containsKey('radius_meters'), isFalse);
      expect(updateJson.containsKey('status'), isFalse);
    });

    test('AdminUserUpdateRequest omits null fields in toJson', () {
      const request = AdminUserUpdateRequest(
        name: 'Novo Nome',
        isActive: false,
      );
      expect(request.toJson(), {
        'name': 'Novo Nome',
        'is_active': false,
      });
    });
  });

  group('AdminContentRepository', () {
    late _FakeHttpClientAdapter adapter;
    late AdminContentRepository repository;

    void setupAdapter(_AdapterHandler handler) {
      adapter = _FakeHttpClientAdapter(handler);
      final dio = Dio()..httpClientAdapter = adapter;
      final apiClient = ApiClient(
        config: const ApiConfig(apiBaseUrl: 'http://localhost:80'),
        dio: dio,
      );
      repository = AdminContentRepository(apiClient: apiClient);
    }

    test('exposes repository via adminContentRepositoryProvider', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(
        container.read(adminContentRepositoryProvider),
        isA<AdminContentRepository>(),
      );
    });

    test('lists, creates and updates courses with pagination and status filter', () async {
      setupAdapter((options) async {
        if (options.method == 'GET') {
          return _jsonResponse(200, {
            'items': [_courseJson()],
            'total': 1,
            'limit': 10,
            'offset': 5,
          });
        }
        return _jsonResponse(options.method == 'POST' ? 201 : 200, _courseJson());
      });

      final page = await repository.listCourses(
        status: ContentStatus.publicado,
        limit: 10,
        offset: 5,
      );
      expect(page.items, hasLength(1));
      expect(page.items.first.slug, 'dsm-fatec-franca');
      expect(page.items.first.audit.createdBy, 'user-1');
      expect(page.total, 1);
      expect(adapter.requests.last.path, '/api/v1/admin/course');
      expect(adapter.requests.last.queryParameters, {
        'status': 'publicado',
        'limit': 10,
        'offset': 5,
      });

      final course = page.items.first;
      await repository.createCourse(course);
      expect(adapter.requests.last.method, 'POST');
      expect(adapter.requests.last.path, '/api/v1/admin/course');
      expect(adapter.requests.last.jsonBody['status'], 'publicado');

      await repository.updateCourse('course-1', course);
      expect(adapter.requests.last.method, 'PUT');
      expect(adapter.requests.last.path, '/api/v1/admin/course/course-1');
      expect(adapter.requests.last.jsonBody.containsKey('status'), isFalse);
    });

    test('lists, creates and updates curriculum, projects, testimonials and faqs', () async {
      setupAdapter((options) async {
        if (options.method == 'GET') {
          if (options.path.endsWith('/curriculum')) {
            return _jsonResponse(200, {
              'items': [_curriculumJson()],
              'total': 1,
              'limit': 20,
              'offset': 0,
            });
          }
          if (options.path.endsWith('/projects')) {
            return _jsonResponse(200, {
              'items': [_projectJson()],
              'total': 1,
              'limit': 20,
              'offset': 0,
            });
          }
          if (options.path.endsWith('/testimonials')) {
            return _jsonResponse(200, {
              'items': [_testimonialJson()],
              'total': 1,
              'limit': 20,
              'offset': 0,
            });
          }
          return _jsonResponse(200, {
            'items': [_faqJson()],
            'total': 1,
            'limit': 20,
            'offset': 0,
          });
        }
        final status = options.method == 'POST' ? 201 : 200;
        if (options.path.contains('/curriculum')) {
          return _jsonResponse(status, _curriculumJson());
        }
        if (options.path.contains('/projects')) {
          return _jsonResponse(status, _projectJson());
        }
        if (options.path.contains('/testimonials')) {
          return _jsonResponse(status, _testimonialJson());
        }
        return _jsonResponse(status, _faqJson());
      });

      final curriculumPage = await repository.listCurriculum();
      expect(curriculumPage.items.single.code, 'DSM101');
      await repository.createCurriculum(curriculumPage.items.single);
      expect(adapter.requests.last.path, '/api/v1/admin/curriculum');
      await repository.updateCurriculum('subj-1', curriculumPage.items.single);
      expect(adapter.requests.last.path, '/api/v1/admin/curriculum/subj-1');

      final projectsPage = await repository.listProjects();
      expect(projectsPage.items.single.technologies, ['Flutter', 'FastAPI']);
      await repository.createProject(projectsPage.items.single);
      expect(adapter.requests.last.path, '/api/v1/admin/projects');
      await repository.updateProject('proj-1', projectsPage.items.single);
      expect(adapter.requests.last.path, '/api/v1/admin/projects/proj-1');

      final testimonialsPage = await repository.listTestimonials();
      expect(
        testimonialsPage.items.single.authorRole,
        TestimonialAuthorRole.egresso,
      );
      await repository.createTestimonial(testimonialsPage.items.single);
      expect(adapter.requests.last.path, '/api/v1/admin/testimonials');
      await repository.updateTestimonial(
        'test-1',
        testimonialsPage.items.single,
      );
      expect(adapter.requests.last.path, '/api/v1/admin/testimonials/test-1');

      final faqsPage = await repository.listFaqs();
      expect(faqsPage.items.single.displayOrder, 1);
      await repository.createFaq(faqsPage.items.single);
      expect(adapter.requests.last.path, '/api/v1/admin/faqs');
      await repository.updateFaq('faq-1', faqsPage.items.single);
      expect(adapter.requests.last.path, '/api/v1/admin/faqs/faq-1');
    });

    test('lists, creates and updates events with qr_token and UTC dates', () async {
      setupAdapter((options) async {
        if (options.method == 'GET') {
          return _jsonResponse(200, {
            'items': [_eventJson()],
            'total': 1,
            'limit': 20,
            'offset': 0,
          });
        }
        return _jsonResponse(options.method == 'POST' ? 201 : 200, _eventJson());
      });

      final eventsPage = await repository.listEvents(status: ContentStatus.publicado);
      final event = eventsPage.items.single;
      expect(event.eventType, AdminEventType.feira);
      expect(event.qrToken, 'DSM-2026-FEIRA-01');

      await repository.createEvent(event);
      expect(adapter.requests.last.method, 'POST');
      expect(adapter.requests.last.path, '/api/v1/admin/events');
      expect(adapter.requests.last.jsonBody['qr_token'], 'DSM-2026-FEIRA-01');
      expect(
        adapter.requests.last.jsonBody.containsKey('radius_meters'),
        isFalse,
      );

      await repository.updateEvent('event-1', event);
      expect(adapter.requests.last.method, 'PUT');
      expect(adapter.requests.last.path, '/api/v1/admin/events/event-1');
      expect(
        adapter.requests.last.jsonBody.containsKey('radius_meters'),
        isFalse,
      );
    });

    test('lists, creates and updates quiz questions with options and weights', () async {
      setupAdapter((options) async {
        if (options.method == 'GET') {
          return _jsonResponse(200, {
            'items': [_quizQuestionJson()],
            'total': 1,
            'limit': 20,
            'offset': 0,
          });
        }
        return _jsonResponse(
          options.method == 'POST' ? 201 : 200,
          _quizQuestionJson(),
        );
      });

      final quizPage = await repository.listQuizQuestions();
      final question = quizPage.items.single;
      expect(question.options, hasLength(2));
      expect(question.options.first.totalWeight, 4);

      await repository.createQuizQuestion(question);
      expect(adapter.requests.last.method, 'POST');
      expect(adapter.requests.last.path, '/api/v1/admin/quiz/questions');
      final sentOptions = adapter.requests.last.jsonBody['options'] as List;
      expect(sentOptions, hasLength(2));
      expect((sentOptions.first as Map)['weight_frontend_mobile'], 3);

      await repository.updateQuizQuestion('quiz-1', question);
      expect(adapter.requests.last.method, 'PUT');
      expect(adapter.requests.last.path, '/api/v1/admin/quiz/questions/quiz-1');
    });

    test('executes updateContentStatus, deleteContent and countPendingApproval', () async {
      setupAdapter((options) async {
        if (options.method == 'PATCH') {
          return _jsonResponse(
            200,
            _projectJson(id: 'proj-1', status: 'publicado'),
          );
        }
        if (options.method == 'DELETE') {
          return _jsonResponse(204, null);
        }
        return _jsonResponse(200, {
          'items': [_eventJson(status: 'pendente_aprovacao')],
          'total': 7,
          'limit': 1,
          'offset': 0,
        });
      });

      final updated = await repository.updateContentStatus(
        AdminContentResource.projects,
        'proj-1',
        ContentStatus.publicado,
      );
      expect(updated['status'], 'publicado');
      expect(adapter.requests.last.method, 'PATCH');
      expect(
        adapter.requests.last.path,
        '/api/v1/admin/projects/proj-1/status',
      );
      expect(adapter.requests.last.jsonBody, {'status': 'publicado'});

      await repository.deleteContent(AdminContentResource.faqs, 'faq-1');
      expect(adapter.requests.last.method, 'DELETE');
      expect(adapter.requests.last.path, '/api/v1/admin/faqs/faq-1');

      final pendingCount = await repository.countPendingApproval(
        AdminContentResource.events,
      );
      expect(pendingCount, 7);
      expect(adapter.requests.last.method, 'GET');
      expect(adapter.requests.last.path, '/api/v1/admin/events');
      expect(adapter.requests.last.queryParameters, {
        'status': 'pendente_aprovacao',
        'limit': 1,
        'offset': 0,
      });
    });

    test('lists contact messages with isResolved true/false/null and resolves message', () async {
      setupAdapter((options) async {
        if (options.method == 'PATCH') {
          return _jsonResponse(
            200,
            _contactMessageJson(id: 'msg-1', isResolved: true),
          );
        }
        return _jsonResponse(200, {
          'items': [_contactMessageJson()],
          'total': 1,
          'limit': 20,
          'offset': 0,
        });
      });

      await repository.listContactMessages();
      expect(adapter.requests.last.path, '/api/v1/admin/contact-messages');
      expect(
        adapter.requests.last.queryParameters.containsKey('is_resolved'),
        isFalse,
      );

      await repository.listContactMessages(isResolved: false, limit: 10, offset: 5);
      expect(adapter.requests.last.queryParameters, {
        'is_resolved': false,
        'limit': 10,
        'offset': 5,
      });

      await repository.listContactMessages(isResolved: true);
      expect(adapter.requests.last.queryParameters['is_resolved'], isTrue);

      final resolved = await repository.resolveContactMessage(
        'msg-1',
        isResolved: true,
      );
      expect(resolved.isResolved, isTrue);
      expect(resolved.resolvedBy, 'coord-1');
      expect(adapter.requests.last.method, 'PATCH');
      expect(
        adapter.requests.last.path,
        '/api/v1/admin/contact-messages/msg-1/resolve',
      );
      expect(adapter.requests.last.jsonBody, {'is_resolved': true});
    });

    test('lists, creates and updates admin users', () async {
      setupAdapter((options) async {
        if (options.method == 'GET') {
          return _jsonResponse(200, {
            'items': [_managedUserJson()],
            'total': 1,
            'limit': 20,
            'offset': 0,
          });
        }
        if (options.method == 'POST') {
          return _jsonResponse(201, _managedUserJson(id: 'usr-2'));
        }
        return _jsonResponse(
          200,
          _managedUserJson(id: 'usr-2', role: 'coordenador', isActive: false),
        );
      });

      final usersPage = await repository.listUsers(limit: 15, offset: 0);
      expect(usersPage.items.single.role, AdminRole.editor);
      expect(adapter.requests.last.path, '/api/v1/admin/users');

      final created = await repository.createUser(
        const AdminUserCreateRequest(
          email: 'editor@fatec.sp.gov.br',
          name: 'Editor DSM',
          password: 'Password123!',
          role: AdminRole.editor,
        ),
      );
      expect(created.id, 'usr-2');
      expect(adapter.requests.last.method, 'POST');
      expect(adapter.requests.last.path, '/api/v1/admin/users');
      expect(adapter.requests.last.jsonBody, {
        'email': 'editor@fatec.sp.gov.br',
        'name': 'Editor DSM',
        'password': 'Password123!',
        'role': 'editor',
      });

      final updated = await repository.updateUser(
        'usr-2',
        const AdminUserUpdateRequest(
          role: AdminRole.coordenador,
          isActive: false,
        ),
      );
      expect(updated.role, AdminRole.coordenador);
      expect(updated.isActive, isFalse);
      expect(adapter.requests.last.method, 'PATCH');
      expect(adapter.requests.last.path, '/api/v1/admin/users/usr-2');
      expect(adapter.requests.last.jsonBody, {
        'role': 'coordenador',
        'is_active': false,
      });
    });

    test('maps 403, 409, 422 and 400 HTTP errors to typed ApiExceptions', () async {
      final errorCases = <(int, String, String, Type)>[
        (403, 'insufficient_permissions', 'Acesso negado.', ForbiddenException),
        (409, 'conflict', 'Registro duplicado.', ConflictException),
        (422, 'validation_error', 'Dados inválidos.', ValidationException),
        (400, 'self_deactivation_forbidden', 'Auto-desativação não permitida.', ValidationException),
      ];

      for (final (status, code, message, expectedType) in errorCases) {
        setupAdapter(
          (_) async => _jsonResponse(status, {
            'error': {
              'code': code,
              'message': message,
              'details': null,
            },
          }),
        );

        await expectLater(
          () => repository.deleteContent(AdminContentResource.faqs, 'faq-1'),
          throwsA(
            predicate<Object>(
              (error) =>
                  error.runtimeType == expectedType &&
                  error is ApiException &&
                  error.statusCode == status &&
                  error.code == code &&
                  error.message == message,
            ),
          ),
        );
      }
    });
  });
}
