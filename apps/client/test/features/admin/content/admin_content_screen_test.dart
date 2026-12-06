import 'package:client/core/design_system/design_system.dart';
import 'package:client/core/privacy/privacy_storage.dart';
import 'package:client/features/admin/auth/admin_user.dart';
import 'package:client/features/admin/auth/auth_notifier.dart';
import 'package:client/features/admin/auth/auth_repository.dart';
import 'package:client/features/admin/auth/token_storage.dart';
import 'package:client/features/admin/content/admin_content_models.dart';
import 'package:client/features/admin/content/admin_content_notifier.dart';
import 'package:client/features/admin/content/admin_content_repository.dart';
import 'package:client/features/admin/content/admin_content_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeAuthRepository implements AuthRepository {
  final AdminUser user;

  const _FakeAuthRepository(this.user);

  @override
  Future<AuthTokenResponse> login({
    required String email,
    required String password,
  }) async {
    return AuthTokenResponse(
      accessToken: 'jwt-test-token',
      tokenType: 'bearer',
      expiresIn: 3600,
      user: user,
    );
  }

  @override
  Future<AdminUser> me() async => user;
}

class _FakeAdminContentRepository extends Fake
    implements AdminContentRepository {
  List<AdminCourseInfo> courses = <AdminCourseInfo>[];
  List<AdminCurriculumSubject> curriculum = <AdminCurriculumSubject>[];
  List<AdminProject> projects = <AdminProject>[];
  List<AdminTestimonial> testimonials = <AdminTestimonial>[];
  List<AdminEvent> events = <AdminEvent>[];
  List<AdminFaq> faqs = <AdminFaq>[];
  List<AdminQuizQuestion> quizQuestions = <AdminQuizQuestion>[];

  final List<String> updateCourseCalls = <String>[];
  final List<({AdminContentResource resource, String id, ContentStatus status})>
      statusCalls =
      <({AdminContentResource resource, String id, ContentStatus status})>[];
  final List<({AdminContentResource resource, String id})> deleteCalls =
      <({AdminContentResource resource, String id})>[];
  final List<AdminEvent> createdEvents = <AdminEvent>[];
  final List<AdminQuizQuestion> createdQuizQuestions = <AdminQuizQuestion>[];

  AdminPage<T> _paginate<T>(
    List<T> all,
    ContentStatus Function(T) getStatus,
    ContentStatus? status,
    int limit,
    int offset,
  ) {
    final filtered = status == null
        ? all
        : all.where((item) => getStatus(item) == status).toList();
    final slice = filtered.skip(offset).take(limit).toList();
    return AdminPage<T>(
      items: slice,
      total: filtered.length,
      limit: limit,
      offset: offset,
    );
  }

  @override
  Future<int> countPendingApproval(AdminContentResource resource) async {
    return switch (resource) {
      AdminContentResource.course =>
        courses.where((e) => e.status == ContentStatus.pendenteAprovacao).length,
      AdminContentResource.curriculum => curriculum
          .where((e) => e.status == ContentStatus.pendenteAprovacao)
          .length,
      AdminContentResource.projects => projects
          .where((e) => e.status == ContentStatus.pendenteAprovacao)
          .length,
      AdminContentResource.testimonials => testimonials
          .where((e) => e.status == ContentStatus.pendenteAprovacao)
          .length,
      AdminContentResource.events =>
        events.where((e) => e.status == ContentStatus.pendenteAprovacao).length,
      AdminContentResource.faqs =>
        faqs.where((e) => e.status == ContentStatus.pendenteAprovacao).length,
      AdminContentResource.quizQuestions => quizQuestions
          .where((e) => e.status == ContentStatus.pendenteAprovacao)
          .length,
    };
  }

  @override
  Future<AdminPage<AdminCourseInfo>> listCourses({
    ContentStatus? status,
    int limit = 20,
    int offset = 0,
  }) async {
    return _paginate(courses, (e) => e.status, status, limit, offset);
  }

  @override
  Future<AdminCourseInfo> createCourse(AdminCourseInfo item) async {
    final created = AdminCourseInfo(
      id: 'course-${courses.length + 1}',
      status: item.status,
      slug: item.slug,
      title: item.title,
      summary: item.summary,
      graduateProfile: item.graduateProfile,
      durationSemesters: item.durationSemesters,
      shifts: item.shifts,
      admissionForms: item.admissionForms,
    );
    courses = [...courses, created];
    return created;
  }

  @override
  Future<AdminCourseInfo> updateCourse(String id, AdminCourseInfo item) async {
    updateCourseCalls.add(id);
    final index = courses.indexWhere((e) => e.id == id);
    final existing = courses[index];
    final updated = AdminCourseInfo(
      id: id,
      status: ContentStatus.pendenteAprovacao,
      audit: existing.audit,
      slug: item.slug,
      title: item.title,
      summary: item.summary,
      graduateProfile: item.graduateProfile,
      durationSemesters: item.durationSemesters,
      shifts: item.shifts,
      admissionForms: item.admissionForms,
    );
    courses[index] = updated;
    return updated;
  }

  @override
  Future<AdminPage<AdminCurriculumSubject>> listCurriculum({
    ContentStatus? status,
    int limit = 20,
    int offset = 0,
  }) async {
    return _paginate(curriculum, (e) => e.status, status, limit, offset);
  }

  @override
  Future<AdminCurriculumSubject> createCurriculum(
    AdminCurriculumSubject item,
  ) async {
    final created = AdminCurriculumSubject(
      id: 'curr-${curriculum.length + 1}',
      status: item.status,
      code: item.code,
      name: item.name,
      semester: item.semester,
      workloadHours: item.workloadHours,
      description: item.description,
    );
    curriculum = [...curriculum, created];
    return created;
  }

  @override
  Future<AdminCurriculumSubject> updateCurriculum(
    String id,
    AdminCurriculumSubject item,
  ) async {
    return item;
  }

  @override
  Future<AdminPage<AdminProject>> listProjects({
    ContentStatus? status,
    int limit = 20,
    int offset = 0,
  }) async {
    return _paginate(projects, (e) => e.status, status, limit, offset);
  }

  @override
  Future<AdminProject> createProject(AdminProject item) async => item;

  @override
  Future<AdminProject> updateProject(String id, AdminProject item) async =>
      item;

  @override
  Future<AdminPage<AdminTestimonial>> listTestimonials({
    ContentStatus? status,
    int limit = 20,
    int offset = 0,
  }) async {
    return _paginate(testimonials, (e) => e.status, status, limit, offset);
  }

  @override
  Future<AdminTestimonial> createTestimonial(AdminTestimonial item) async =>
      item;

  @override
  Future<AdminTestimonial> updateTestimonial(
    String id,
    AdminTestimonial item,
  ) async =>
      item;

  @override
  Future<AdminPage<AdminEvent>> listEvents({
    ContentStatus? status,
    int limit = 20,
    int offset = 0,
  }) async {
    return _paginate(events, (e) => e.status, status, limit, offset);
  }

  @override
  Future<AdminEvent> createEvent(AdminEvent item) async {
    final created = AdminEvent(
      id: 'evt-${events.length + 1}',
      status: item.status,
      title: item.title,
      description: item.description,
      eventType: item.eventType,
      locationName: item.locationName,
      latitude: item.latitude,
      longitude: item.longitude,
      startsAt: item.startsAt,
      endsAt: item.endsAt,
      qrToken: item.qrToken.isEmpty ? 'QR-AUTO-123' : item.qrToken,
    );
    events = [...events, created];
    createdEvents.add(created);
    return created;
  }

  @override
  Future<AdminEvent> updateEvent(String id, AdminEvent item) async => item;

  @override
  Future<AdminPage<AdminFaq>> listFaqs({
    ContentStatus? status,
    int limit = 20,
    int offset = 0,
  }) async {
    return _paginate(faqs, (e) => e.status, status, limit, offset);
  }

  @override
  Future<AdminFaq> createFaq(AdminFaq item) async => item;

  @override
  Future<AdminFaq> updateFaq(String id, AdminFaq item) async => item;

  @override
  Future<AdminPage<AdminQuizQuestion>> listQuizQuestions({
    ContentStatus? status,
    int limit = 20,
    int offset = 0,
  }) async {
    return _paginate(quizQuestions, (e) => e.status, status, limit, offset);
  }

  @override
  Future<AdminQuizQuestion> createQuizQuestion(AdminQuizQuestion item) async {
    final created = AdminQuizQuestion(
      id: 'quiz-${quizQuestions.length + 1}',
      status: item.status,
      prompt: item.prompt,
      displayOrder: item.displayOrder,
      options: item.options,
    );
    quizQuestions = [...quizQuestions, created];
    createdQuizQuestions.add(created);
    return created;
  }

  @override
  Future<AdminQuizQuestion> updateQuizQuestion(
    String id,
    AdminQuizQuestion item,
  ) async =>
      item;

  @override
  Future<Map<String, dynamic>> updateContentStatus(
    AdminContentResource resource,
    String id,
    ContentStatus status,
  ) async {
    statusCalls.add((resource: resource, id: id, status: status));
    if (resource == AdminContentResource.course) {
      final index = courses.indexWhere((e) => e.id == id);
      if (index >= 0) {
        final c = courses[index];
        courses[index] = AdminCourseInfo(
          id: c.id,
          status: status,
          audit: AdminAuditFields(
            createdBy: c.audit.createdBy,
            approvedBy: status == ContentStatus.publicado
                ? 'Coordenação DSM'
                : c.audit.approvedBy,
            approvedAt: status == ContentStatus.publicado
                ? DateTime.utc(2026, 12, 6, 19, 30)
                : c.audit.approvedAt,
            createdAt: c.audit.createdAt,
            updatedAt: DateTime.utc(2026, 12, 6, 19, 30),
          ),
          slug: c.slug,
          title: c.title,
          summary: c.summary,
          graduateProfile: c.graduateProfile,
          durationSemesters: c.durationSemesters,
          shifts: c.shifts,
          admissionForms: c.admissionForms,
        );
      }
    }
    return <String, dynamic>{'id': id, 'status': status.apiValue};
  }

  @override
  Future<void> deleteContent(AdminContentResource resource, String id) async {
    deleteCalls.add((resource: resource, id: id));
    if (resource == AdminContentResource.course) {
      courses.removeWhere((e) => e.id == id);
    }
  }
}

AdminUser _coordinatorUser() => const AdminUser(
      id: 'u-coord',
      email: 'coordenacao@fatec.sp.gov.br',
      name: 'Coordenação DSM',
      role: AdminRole.coordenador,
      isActive: true,
    );

AdminUser _editorUser() => const AdminUser(
      id: 'u-editor',
      email: 'editor@fatec.sp.gov.br',
      name: 'Editor DSM',
      role: AdminRole.editor,
      isActive: true,
    );

void main() {
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  Future<ProviderContainer> pumpScreen(
    WidgetTester tester, {
    required AdminUser user,
    required _FakeAdminContentRepository repository,
    Size size = const Size(1280, 900),
    double textScale = 1.0,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        authRepositoryProvider.overrideWithValue(_FakeAuthRepository(user)),
        tokenStorageProvider.overrideWithValue(InMemoryTokenStorage()),
        adminContentRepositoryProvider.overrideWithValue(repository),
      ],
    );
    addTearDown(container.dispose);

    await container.read(authNotifierProvider.notifier).login(
          email: user.email,
          password: 'Password123!',
        );

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(
      UncontrolledProviderScope(
        key: UniqueKey(),
        container: container,
        child: MaterialApp(
          theme: AppTheme.light(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(textScale),
            ),
            child: child!,
          ),
          home: const AdminContentScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  List<AdminCourseInfo> sampleCourses() => [
        AdminCourseInfo(
          id: 'c-draft',
          status: ContentStatus.rascunho,
          slug: 'dsm-rascunho',
          title: 'DSM Rascunho',
          summary: 'Resumo do rascunho',
          graduateProfile: 'Perfil egresso',
          durationSemesters: 6,
          shifts: const ['Noturno'],
          admissionForms: const ['Vestibular'],
        ),
        AdminCourseInfo(
          id: 'c-pending',
          status: ContentStatus.pendenteAprovacao,
          slug: 'dsm-pendente',
          title: 'DSM Pendente',
          summary: 'Resumo pendente',
          graduateProfile: 'Perfil egresso',
          durationSemesters: 6,
          shifts: const ['Noturno'],
          admissionForms: const ['Vestibular'],
        ),
        AdminCourseInfo(
          id: 'c-pub',
          status: ContentStatus.publicado,
          audit: AdminAuditFields(
            createdBy: 'Editor DSM',
            approvedBy: '550e8400-e29b-41d4-a716-446655440000',
            approvedAt: DateTime.utc(2026, 12, 1, 14, 30),
            createdAt: DateTime.utc(2026, 11, 20, 10, 0),
            updatedAt: DateTime.utc(2026, 12, 1, 14, 30),
          ),
          slug: 'dsm-publicado',
          title: 'DSM Publicado',
          summary: 'Resumo publicado',
          graduateProfile: 'Perfil egresso',
          durationSemesters: 6,
          shifts: const ['Noturno'],
          admissionForms: const ['Vestibular'],
        ),
      ];

  testWidgets(
    'differentiates editor vs coordinator actions and approval metadata (RN07)',
    (tester) async {
      final repo = _FakeAdminContentRepository()..courses = sampleCourses();

      await pumpScreen(tester, user: _editorUser(), repository: repo);

      expect(find.byKey(const Key('new_content_button')), findsOneWidget);
      expect(find.byKey(const Key('edit_content_button_c-draft')), findsOneWidget);
      expect(
        find.byKey(const Key('submit_approval_button_c-draft')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('submit_approval_button_c-pending')),
        findsNothing,
      );
      expect(find.byKey(const Key('pending_approval_badge')), findsNothing);
      expect(find.text('Aprovar e Publicar'), findsNothing);
      expect(find.text('Arquivar'), findsNothing);
      expect(find.text('Excluir'), findsNothing);

      await tester.tap(find.byKey(const Key('submit_approval_button_c-draft')));
      await tester.pumpAndSettle();
      expect(
        repo.statusCalls.last,
        (
          resource: AdminContentResource.course,
          id: 'c-draft',
          status: ContentStatus.pendenteAprovacao,
        ),
      );

      final coordRepo = _FakeAdminContentRepository()..courses = sampleCourses();
      await pumpScreen(tester, user: _coordinatorUser(), repository: coordRepo);

      expect(find.byKey(const Key('pending_approval_badge')), findsOneWidget);
      expect(find.text('1 pendente(s) de aprovação'), findsOneWidget);
      expect(
        find.byKey(const Key('approve_publish_button_c-pending')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('archive_content_button_c-pending')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('delete_content_button_c-pending')),
        findsOneWidget,
      );
      expect(find.textContaining('Aprovado pela coordenação em'), findsOneWidget);
      expect(find.textContaining('550e8400'), findsNothing);
    },
  );

  testWidgets(
    'editor editing published item sees downgrade warning dialog before saving',
    (tester) async {
      final repo = _FakeAdminContentRepository()..courses = sampleCourses();
      await pumpScreen(tester, user: _editorUser(), repository: repo);

      await tester.tap(find.byKey(const Key('edit_content_button_c-pub')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('course_title_field')),
        'DSM Publicado Editado',
      );
      await tester.tap(find.byKey(const Key('content_form_save_button')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('editor_downgrade_warning_dialog')),
        findsOneWidget,
      );
      expect(repo.updateCourseCalls, isEmpty);

      await tester.tap(find.byKey(const Key('editor_downgrade_confirm_button')));
      await tester.pumpAndSettle();

      expect(repo.updateCourseCalls, ['c-pub']);
      expect(find.text('DSM Publicado Editado'), findsOneWidget);
    },
  );

  testWidgets(
    'coordinator approves pending item and deletes item with confirmation dialog',
    (tester) async {
      final repo = _FakeAdminContentRepository()..courses = sampleCourses();
      await pumpScreen(tester, user: _coordinatorUser(), repository: repo);

      await tester.tap(find.byKey(const Key('approve_publish_button_c-pending')));
      await tester.pumpAndSettle();

      expect(
        repo.statusCalls.last,
        (
          resource: AdminContentResource.course,
          id: 'c-pending',
          status: ContentStatus.publicado,
        ),
      );
      expect(find.text('0 pendente(s) de aprovação'), findsOneWidget);

      await tester.tap(find.byKey(const Key('delete_content_button_c-draft')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('delete_confirm_dialog')), findsOneWidget);
      expect(repo.deleteCalls, isEmpty);

      await tester.tap(find.byKey(const Key('delete_confirm_button')));
      await tester.pumpAndSettle();

      expect(repo.deleteCalls, [
        (resource: AdminContentResource.course, id: 'c-draft'),
      ]);
      expect(find.text('DSM Rascunho'), findsNothing);
    },
  );

  testWidgets(
    'event card displays qr_token and QR modal renders QrImageView',
    (tester) async {
      final repo = _FakeAdminContentRepository()
        ..events = [
          AdminEvent(
            id: 'evt-1',
            status: ContentStatus.publicado,
            title: 'Feira Tecnológica DSM',
            description: 'Mostra de projetos',
            eventType: AdminEventType.feira,
            locationName: 'Auditório Fatec',
            startsAt: DateTime.utc(2026, 12, 10, 14, 0),
            endsAt: DateTime.utc(2026, 12, 10, 18, 0),
            qrToken: 'DSM-EVENT-2026-TOKEN',
          ),
        ];

      await pumpScreen(tester, user: _coordinatorUser(), repository: repo);

      await tester.tap(find.byKey(const Key('resource_chip_events')));
      await tester.pumpAndSettle();

      expect(find.text('Feira Tecnológica DSM'), findsOneWidget);
      expect(find.text('Código QR: DSM-EVENT-2026-TOKEN'), findsOneWidget);

      await tester.tap(find.byKey(const Key('event_qr_button_evt-1')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('event_qr_image')), findsOneWidget);
      expect(find.byType(QrImageView), findsOneWidget);
      expect(find.byKey(const Key('event_qr_token_text')), findsOneWidget);
    },
  );

  testWidgets(
    'event form validates ends_at > starts_at and geofence coordinates',
    (tester) async {
      final repo = _FakeAdminContentRepository();
      await pumpScreen(tester, user: _coordinatorUser(), repository: repo);

      await tester.tap(find.byKey(const Key('resource_chip_events')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('new_content_button')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('event_title_field')),
        'Workshop Flutter',
      );
      await tester.enterText(
        find.byKey(const Key('event_description_field')),
        'Oficina prática',
      );
      await tester.enterText(
        find.byKey(const Key('event_location_field')),
        'Lab 01',
      );
      await tester.enterText(
        find.byKey(const Key('event_starts_at_field')),
        '2026-12-10T18:00:00Z',
      );
      await tester.enterText(
        find.byKey(const Key('event_ends_at_field')),
        '2026-12-10T14:00:00Z',
      );
      await tester.enterText(
        find.byKey(const Key('event_latitude_field')),
        '95.0',
      );
      await tester.enterText(
        find.byKey(const Key('event_longitude_field')),
        '-200.0',
      );

      expect(find.byKey(const Key('event_radius_meters_field')), findsNothing);
      expect(
        find.text(
          'Quando informadas as coordenadas, a validação de presença utiliza o raio institucional padrão de 150 m.',
        ),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('content_form_save_button')));
      await tester.pumpAndSettle();

      expect(
        find.text('A data de término deve ser posterior à data de início.'),
        findsOneWidget,
      );
      expect(find.text('Latitude deve estar entre -90 e 90.'), findsOneWidget);
      expect(
        find.text('Longitude deve estar entre -180 e 180.'),
        findsOneWidget,
      );
      expect(repo.createdEvents, isEmpty);

      await tester.enterText(
        find.byKey(const Key('event_ends_at_field')),
        '2026-12-10T20:00:00Z',
      );
      await tester.enterText(
        find.byKey(const Key('event_latitude_field')),
        '-23.5505',
      );
      await tester.enterText(
        find.byKey(const Key('event_longitude_field')),
        '-46.6333',
      );

      await tester.tap(find.byKey(const Key('content_form_save_button')));
      await tester.pumpAndSettle();

      expect(repo.createdEvents, hasLength(1));
      expect(repo.createdEvents.first.latitude, closeTo(-23.5505, 0.0001));
      expect(
        repo.createdEvents.first.toCreateJson().containsKey('radius_meters'),
        isFalse,
      );
    },
  );

  testWidgets(
    'editor status selector during creation only offers rascunho and pendente',
    (tester) async {
      final repo = _FakeAdminContentRepository();
      await pumpScreen(tester, user: _editorUser(), repository: repo);

      await tester.tap(find.byKey(const Key('new_content_button')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('content_form_status_dropdown')));
      await tester.pumpAndSettle();

      // Background filter chips still hold 1 'Publicado' & 1 'Arquivado',
      // while the dropdown menu adds only 'Rascunho' & 'Pendente de Aprovação'.
      expect(find.text('Rascunho'), findsNWidgets(3));
      expect(find.text('Pendente de Aprovação'), findsNWidgets(2));
      expect(find.text('Publicado'), findsOneWidget);
      expect(find.text('Arquivado'), findsOneWidget);
    },
  );

  testWidgets(
    'status filter and pagination work as expected',
    (tester) async {
      final repo = _FakeAdminContentRepository()
        ..courses = [
          for (var i = 1; i <= 25; i++)
            AdminCourseInfo(
              id: 'c-$i',
              status: i.isEven
                  ? ContentStatus.publicado
                  : ContentStatus.rascunho,
              slug: 'dsm-$i',
              title: 'Curso DSM $i',
              summary: 'Resumo $i',
              graduateProfile: 'Perfil $i',
              durationSemesters: 6,
            ),
        ];

      await pumpScreen(tester, user: _coordinatorUser(), repository: repo);

      expect(find.text('Curso DSM 1'), findsOneWidget);
      final nextBtn = find.byKey(const Key('pagination_next_button'));
      await tester.scrollUntilVisible(
        nextBtn,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(nextBtn);
      await tester.pumpAndSettle();

      expect(find.text('Curso DSM 21'), findsOneWidget);

      final prevBtn = find.byKey(const Key('pagination_previous_button'));
      await tester.scrollUntilVisible(
        prevBtn,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(prevBtn);
      await tester.pumpAndSettle();

      final filterDraft = find.byKey(const Key('status_filter_rascunho'));
      await tester.scrollUntilVisible(
        filterDraft,
        -400,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(filterDraft);
      await tester.pumpAndSettle();
      await tester.tap(filterDraft);
      await tester.pumpAndSettle();

      expect(find.text('Curso DSM 1'), findsOneWidget);
      expect(find.text('Curso DSM 2'), findsNothing);
    },
  );

  testWidgets(
    'quiz question form validates minimum 2 alternatives and profile weights sum > 0',
    (tester) async {
      final repo = _FakeAdminContentRepository();
      await pumpScreen(tester, user: _coordinatorUser(), repository: repo);

      await tester.tap(find.byKey(const Key('resource_chip_quizQuestions')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('new_content_button')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('quiz_prompt_field')),
        'Qual atividade você prefere?',
      );
      await tester.enterText(
        find.byKey(const Key('quiz_option_label_0')),
        'Criar interfaces',
      );

      final removeBtn = find.byKey(const Key('quiz_remove_option_button_1'));
      await tester.ensureVisible(removeBtn);
      await tester.tap(removeBtn);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('content_form_save_button')));
      await tester.pumpAndSettle();

      expect(
        find.text('Adicione pelo menos 2 alternativas para a pergunta.'),
        findsOneWidget,
      );
      expect(
        find.text('A soma dos 4 pesos deve ser maior que zero.'),
        findsOneWidget,
      );
      expect(repo.createdQuizQuestions, isEmpty);

      final addBtn = find.byKey(const Key('quiz_add_option_button'));
      await tester.ensureVisible(addBtn);
      await tester.tap(addBtn);
      await tester.pumpAndSettle();

      final label1 = find.byKey(const Key('quiz_option_label_1'));
      await tester.ensureVisible(label1);
      await tester.enterText(label1, 'Modelar banco de dados');
      final wFrontend0 = find.byKey(const Key('quiz_option_weight_frontend_0'));
      await tester.ensureVisible(wFrontend0);
      await tester.enterText(wFrontend0, '3');
      final wBackend1 = find.byKey(const Key('quiz_option_weight_backend_1'));
      await tester.ensureVisible(wBackend1);
      await tester.enterText(wBackend1, '3');

      await tester.tap(find.byKey(const Key('content_form_save_button')));
      await tester.pumpAndSettle();

      expect(repo.createdQuizQuestions, hasLength(1));
      expect(repo.createdQuizQuestions.first.options, hasLength(2));
    },
  );

  testWidgets(
    'renders without overflow at 360x800 and 1280x900 with TextScaler.linear(2.0)',
    (tester) async {
      final repo = _FakeAdminContentRepository()..courses = sampleCourses();

      await pumpScreen(
        tester,
        user: _coordinatorUser(),
        repository: repo,
        size: const Size(360, 800),
        textScale: 2.0,
      );
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(
        find.text('DSM Publicado'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(tester.takeException(), isNull);
      expect(find.text('DSM Publicado'), findsOneWidget);

      await pumpScreen(
        tester,
        user: _coordinatorUser(),
        repository: repo,
        size: const Size(1280, 900),
        textScale: 2.0,
      );
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(
        find.text('DSM Publicado'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(tester.takeException(), isNull);
      expect(find.text('DSM Publicado'), findsOneWidget);
    },
  );

  testWidgets(
    'event form validates latitude and longitude as a pair',
    (tester) async {
      final repo = _FakeAdminContentRepository();
      await pumpScreen(tester, user: _coordinatorUser(), repository: repo);

      await tester.tap(find.byKey(const Key('resource_chip_events')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('new_content_button')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('event_title_field')),
        'Workshop Geo',
      );
      await tester.enterText(
        find.byKey(const Key('event_description_field')),
        'Oficina',
      );
      await tester.enterText(
        find.byKey(const Key('event_location_field')),
        'Lab 02',
      );
      await tester.enterText(
        find.byKey(const Key('event_starts_at_field')),
        '2026-12-10 14:00',
      );
      await tester.enterText(
        find.byKey(const Key('event_ends_at_field')),
        '2026-12-10 18:00',
      );
      await tester.enterText(
        find.byKey(const Key('event_latitude_field')),
        '-23.5505',
      );

      await tester.tap(find.byKey(const Key('content_form_save_button')));
      await tester.pumpAndSettle();

      expect(find.text('Informe latitude e longitude juntas.'), findsOneWidget);
      expect(repo.createdEvents, isEmpty);

      await tester.enterText(
        find.byKey(const Key('event_latitude_field')),
        '',
      );
      await tester.enterText(
        find.byKey(const Key('event_longitude_field')),
        '-46.6333',
      );

      await tester.tap(find.byKey(const Key('content_form_save_button')));
      await tester.pumpAndSettle();

      expect(find.text('Informe latitude e longitude juntas.'), findsOneWidget);
      expect(repo.createdEvents, isEmpty);
    },
  );

  testWidgets(
    'course slug, curriculum workload and quiz weights validate labels and upper bounds',
    (tester) async {
      final repo = _FakeAdminContentRepository();
      await pumpScreen(tester, user: _coordinatorUser(), repository: repo);

      await tester.tap(find.byKey(const Key('new_content_button')));
      await tester.pumpAndSettle();

      expect(find.text('Identificador na URL'), findsOneWidget);
      await tester.tap(find.byKey(const Key('content_form_save_button')));
      await tester.pumpAndSettle();
      expect(find.text('Informe o identificador na URL.'), findsOneWidget);

      await tester.tap(find.byKey(const Key('content_form_cancel_button')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('resource_chip_curriculum')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('new_content_button')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('curriculum_workload_field')),
        '40000',
      );
      await tester.tap(find.byKey(const Key('content_form_save_button')));
      await tester.pumpAndSettle();
      expect(find.text('Valor máximo: 32767.'), findsOneWidget);

      await tester.tap(find.byKey(const Key('content_form_cancel_button')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('resource_chip_quizQuestions')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('new_content_button')));
      await tester.pumpAndSettle();

      final wFrontend0 = find.byKey(const Key('quiz_option_weight_frontend_0'));
      await tester.ensureVisible(wFrontend0);
      await tester.enterText(wFrontend0, '40000');
      await tester.tap(find.byKey(const Key('content_form_save_button')));
      await tester.pumpAndSettle();
      expect(find.text('Valor máximo: 32767'), findsOneWidget);
    },
  );

  test(
    'AdminContentNotifier.updateStatus steps back offset on orphan filtered page and load handles dual errors',
    () async {
      final repo = _FakeAdminContentRepository()
        ..courses = [
          for (var i = 1; i <= 21; i++)
            AdminCourseInfo(
              id: 'c-$i',
              status: ContentStatus.pendenteAprovacao,
              slug: 'dsm-$i',
              title: 'Curso $i',
              summary: 'Resumo $i',
              graduateProfile: 'Perfil $i',
              durationSemesters: 6,
            ),
        ];

      final notifier = AdminContentNotifier(repository: repo);
      await notifier.selectStatusFilter(ContentStatus.pendenteAprovacao);
      await notifier.nextPage();

      expect(notifier.state.offset, 20);
      expect(notifier.state.items, hasLength(1));

      final ok = await notifier.updateStatus('c-21', ContentStatus.publicado);
      expect(ok, isTrue);
      expect(notifier.state.offset, 0);
      expect(notifier.state.items, hasLength(20));

      final failingRepo = _FailingAdminContentRepository();
      final failingNotifier = AdminContentNotifier(repository: failingRepo);
      await failingNotifier.load();
      expect(failingNotifier.state.isLoading, isFalse);
      expect(
        failingNotifier.state.errorMessage,
        'Não foi possível carregar o conteúdo.',
      );
    },
  );
}

class _FailingAdminContentRepository extends _FakeAdminContentRepository {
  @override
  Future<AdminPage<AdminCourseInfo>> listCourses({
    ContentStatus? status,
    int limit = 20,
    int offset = 0,
  }) async {
    throw Exception('page failure');
  }

  @override
  Future<int> countPendingApproval(AdminContentResource resource) async {
    await Future<void>.delayed(Duration.zero);
    throw Exception('pending failure');
  }
}
