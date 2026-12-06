import '../../../core/design_system/components/ds_badge.dart';
import '../auth/admin_user.dart';

enum ContentStatus {
  rascunho('rascunho', 'Rascunho', DsBadgeTone.neutral),
  pendenteAprovacao(
    'pendente_aprovacao',
    'Pendente de Aprovação',
    DsBadgeTone.warning,
  ),
  publicado('publicado', 'Publicado', DsBadgeTone.success),
  arquivado('arquivado', 'Arquivado', DsBadgeTone.info);

  final String apiValue;
  final String label;
  final DsBadgeTone badgeTone;

  const ContentStatus(this.apiValue, this.label, this.badgeTone);

  static ContentStatus fromApi(String raw) {
    return switch (raw.trim().toLowerCase()) {
      'rascunho' => ContentStatus.rascunho,
      'pendente_aprovacao' => ContentStatus.pendenteAprovacao,
      'publicado' => ContentStatus.publicado,
      'arquivado' => ContentStatus.arquivado,
      _ => throw FormatException('Status de conteúdo desconhecido: $raw'),
    };
  }
}

enum AdminContentResource {
  course('/api/v1/admin/course', 'Informações do Curso', 'Curso'),
  curriculum('/api/v1/admin/curriculum', 'Matriz Curricular', 'Matriz'),
  projects('/api/v1/admin/projects', 'Projetos', 'Projetos'),
  testimonials('/api/v1/admin/testimonials', 'Depoimentos', 'Depoimentos'),
  events('/api/v1/admin/events', 'Eventos', 'Eventos'),
  faqs('/api/v1/admin/faqs', 'Perguntas Frequentes', 'FAQs'),
  quizQuestions('/api/v1/admin/quiz/questions', 'Quiz Vocacional', 'Quiz');

  final String apiPath;
  final String label;
  final String shortLabel;

  const AdminContentResource(this.apiPath, this.label, this.shortLabel);
}

enum TestimonialAuthorRole {
  estudante('estudante', 'Estudante'),
  egresso('egresso', 'Egresso');

  final String apiValue;
  final String label;

  const TestimonialAuthorRole(this.apiValue, this.label);

  static TestimonialAuthorRole fromApi(String raw) {
    return switch (raw.trim().toLowerCase()) {
      'estudante' => TestimonialAuthorRole.estudante,
      'egresso' => TestimonialAuthorRole.egresso,
      _ => throw FormatException('Papel do autor desconhecido: $raw'),
    };
  }
}

enum AdminEventType {
  divulgacao('divulgacao', 'Divulgação'),
  vestibular('vestibular', 'Vestibular'),
  palestra('palestra', 'Palestra'),
  feira('feira', 'Feira'),
  outro('outro', 'Outro');

  final String apiValue;
  final String label;

  const AdminEventType(this.apiValue, this.label);

  static AdminEventType fromApi(String raw) {
    return switch (raw.trim().toLowerCase()) {
      'divulgacao' => AdminEventType.divulgacao,
      'vestibular' => AdminEventType.vestibular,
      'palestra' => AdminEventType.palestra,
      'feira' => AdminEventType.feira,
      'outro' => AdminEventType.outro,
      _ => throw FormatException('Tipo de evento desconhecido: $raw'),
    };
  }
}

class AdminPage<T> {
  final List<T> items;
  final int total;
  final int limit;
  final int offset;

  const AdminPage({
    required this.items,
    required this.total,
    required this.limit,
    required this.offset,
  });

  bool get hasPrevious => offset > 0;
  bool get hasNext => offset + items.length < total;

  factory AdminPage.fromJson(
    Map<String, dynamic> json,
    T Function(Map<String, dynamic>) itemParser,
  ) {
    final rawItems = json['items'] as List<dynamic>? ?? const <dynamic>[];
    final items = rawItems
        .map((item) => itemParser(Map<String, dynamic>.from(item as Map)))
        .toList();
    return AdminPage<T>(
      items: items,
      total: (json['total'] as num?)?.toInt() ?? items.length,
      limit: (json['limit'] as num?)?.toInt() ?? 20,
      offset: (json['offset'] as num?)?.toInt() ?? 0,
    );
  }
}

class AdminAuditFields {
  final String? createdBy;
  final String? approvedBy;
  final DateTime? approvedAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  const AdminAuditFields({
    this.createdBy,
    this.approvedBy,
    this.approvedAt,
    required this.createdAt,
    required this.updatedAt,
  });

  factory AdminAuditFields.empty() {
    final epoch = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    return AdminAuditFields(createdAt: epoch, updatedAt: epoch);
  }

  factory AdminAuditFields.fromJson(Map<String, dynamic> json) {
    return AdminAuditFields(
      createdBy: json['created_by']?.toString(),
      approvedBy: json['approved_by']?.toString(),
      approvedAt: _parseNullableDateTime(json['approved_at']),
      createdAt: _parseDateTime(json['created_at']),
      updatedAt: _parseDateTime(json['updated_at']),
    );
  }
}

class AdminCourseInfo {
  final String id;
  final ContentStatus status;
  final AdminAuditFields audit;
  final String slug;
  final String title;
  final String summary;
  final String graduateProfile;
  final int durationSemesters;
  final List<String> shifts;
  final List<String> admissionForms;

  AdminCourseInfo({
    this.id = '',
    this.status = ContentStatus.pendenteAprovacao,
    AdminAuditFields? audit,
    required this.slug,
    required this.title,
    required this.summary,
    required this.graduateProfile,
    required this.durationSemesters,
    this.shifts = const <String>[],
    this.admissionForms = const <String>[],
  }) : audit = audit ?? AdminAuditFields.empty();

  factory AdminCourseInfo.fromJson(Map<String, dynamic> json) {
    return AdminCourseInfo(
      id: json['id'].toString(),
      status: ContentStatus.fromApi(json['status'] as String),
      audit: AdminAuditFields.fromJson(json),
      slug: json['slug'] as String,
      title: json['title'] as String,
      summary: json['summary'] as String,
      graduateProfile: json['graduate_profile'] as String,
      durationSemesters: (json['duration_semesters'] as num).toInt(),
      shifts: _parseStringList(json['shifts']),
      admissionForms: _parseStringList(json['admission_forms']),
    );
  }

  Map<String, dynamic> toUpdateJson() {
    return <String, dynamic>{
      'slug': slug.trim(),
      'title': title.trim(),
      'summary': summary.trim(),
      'graduate_profile': graduateProfile.trim(),
      'duration_semesters': durationSemesters,
      'shifts': shifts,
      'admission_forms': admissionForms,
    };
  }

  Map<String, dynamic> toCreateJson({ContentStatus? status}) {
    return <String, dynamic>{
      ...toUpdateJson(),
      'status': (status ?? this.status).apiValue,
    };
  }
}

class AdminCurriculumSubject {
  final String id;
  final ContentStatus status;
  final AdminAuditFields audit;
  final String code;
  final String name;
  final int semester;
  final int workloadHours;
  final String description;

  AdminCurriculumSubject({
    this.id = '',
    this.status = ContentStatus.pendenteAprovacao,
    AdminAuditFields? audit,
    required this.code,
    required this.name,
    required this.semester,
    required this.workloadHours,
    required this.description,
  }) : audit = audit ?? AdminAuditFields.empty();

  factory AdminCurriculumSubject.fromJson(Map<String, dynamic> json) {
    return AdminCurriculumSubject(
      id: json['id'].toString(),
      status: ContentStatus.fromApi(json['status'] as String),
      audit: AdminAuditFields.fromJson(json),
      code: json['code'] as String,
      name: json['name'] as String,
      semester: (json['semester'] as num).toInt(),
      workloadHours: (json['workload_hours'] as num).toInt(),
      description: json['description'] as String,
    );
  }

  Map<String, dynamic> toUpdateJson() {
    return <String, dynamic>{
      'code': code.trim(),
      'name': name.trim(),
      'semester': semester,
      'workload_hours': workloadHours,
      'description': description.trim(),
    };
  }

  Map<String, dynamic> toCreateJson({ContentStatus? status}) {
    return <String, dynamic>{
      ...toUpdateJson(),
      'status': (status ?? this.status).apiValue,
    };
  }
}

class AdminProject {
  final String id;
  final ContentStatus status;
  final AdminAuditFields audit;
  final String title;
  final String summary;
  final String description;
  final String? imageUrl;
  final List<String> technologies;
  final String semesterLabel;
  final List<String> authors;
  final String? repositoryUrl;

  AdminProject({
    this.id = '',
    this.status = ContentStatus.pendenteAprovacao,
    AdminAuditFields? audit,
    required this.title,
    required this.summary,
    required this.description,
    this.imageUrl,
    this.technologies = const <String>[],
    required this.semesterLabel,
    this.authors = const <String>[],
    this.repositoryUrl,
  }) : audit = audit ?? AdminAuditFields.empty();

  factory AdminProject.fromJson(Map<String, dynamic> json) {
    return AdminProject(
      id: json['id'].toString(),
      status: ContentStatus.fromApi(json['status'] as String),
      audit: AdminAuditFields.fromJson(json),
      title: json['title'] as String,
      summary: json['summary'] as String,
      description: json['description'] as String,
      imageUrl: json['image_url'] as String?,
      technologies: _parseStringList(json['technologies']),
      semesterLabel: json['semester_label'] as String,
      authors: _parseStringList(json['authors']),
      repositoryUrl: json['repository_url'] as String?,
    );
  }

  Map<String, dynamic> toUpdateJson() {
    return <String, dynamic>{
      'title': title.trim(),
      'summary': summary.trim(),
      'description': description.trim(),
      'image_url': _normalizeOptionalString(imageUrl),
      'technologies': technologies,
      'semester_label': semesterLabel.trim(),
      'authors': authors,
      'repository_url': _normalizeOptionalString(repositoryUrl),
    };
  }

  Map<String, dynamic> toCreateJson({ContentStatus? status}) {
    return <String, dynamic>{
      ...toUpdateJson(),
      'status': (status ?? this.status).apiValue,
    };
  }
}

class AdminTestimonial {
  final String id;
  final ContentStatus status;
  final AdminAuditFields audit;
  final String authorName;
  final TestimonialAuthorRole authorRole;
  final int? graduationYear;
  final String quote;
  final String? photoUrl;

  AdminTestimonial({
    this.id = '',
    this.status = ContentStatus.pendenteAprovacao,
    AdminAuditFields? audit,
    required this.authorName,
    required this.authorRole,
    this.graduationYear,
    required this.quote,
    this.photoUrl,
  }) : audit = audit ?? AdminAuditFields.empty();

  factory AdminTestimonial.fromJson(Map<String, dynamic> json) {
    return AdminTestimonial(
      id: json['id'].toString(),
      status: ContentStatus.fromApi(json['status'] as String),
      audit: AdminAuditFields.fromJson(json),
      authorName: json['author_name'] as String,
      authorRole: TestimonialAuthorRole.fromApi(json['author_role'] as String),
      graduationYear: (json['graduation_year'] as num?)?.toInt(),
      quote: json['quote'] as String,
      photoUrl: json['photo_url'] as String?,
    );
  }

  Map<String, dynamic> toUpdateJson() {
    return <String, dynamic>{
      'author_name': authorName.trim(),
      'author_role': authorRole.apiValue,
      'graduation_year': graduationYear,
      'quote': quote.trim(),
      'photo_url': _normalizeOptionalString(photoUrl),
    };
  }

  Map<String, dynamic> toCreateJson({ContentStatus? status}) {
    return <String, dynamic>{
      ...toUpdateJson(),
      'status': (status ?? this.status).apiValue,
    };
  }
}

class AdminEvent {
  final String id;
  final ContentStatus status;
  final AdminAuditFields audit;
  final String title;
  final String description;
  final AdminEventType eventType;
  final String locationName;
  final double? latitude;
  final double? longitude;
  final DateTime startsAt;
  final DateTime endsAt;
  final String qrToken;

  AdminEvent({
    this.id = '',
    this.status = ContentStatus.pendenteAprovacao,
    AdminAuditFields? audit,
    required this.title,
    required this.description,
    required this.eventType,
    required this.locationName,
    this.latitude,
    this.longitude,
    required this.startsAt,
    required this.endsAt,
    this.qrToken = '',
  }) : audit = audit ?? AdminAuditFields.empty();

  factory AdminEvent.fromJson(Map<String, dynamic> json) {
    return AdminEvent(
      id: json['id'].toString(),
      status: ContentStatus.fromApi(json['status'] as String),
      audit: AdminAuditFields.fromJson(json),
      title: json['title'] as String,
      description: json['description'] as String,
      eventType: AdminEventType.fromApi(json['event_type'] as String),
      locationName: json['location_name'] as String,
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
      startsAt: _parseDateTime(json['starts_at']),
      endsAt: _parseDateTime(json['ends_at']),
      qrToken: json['qr_token'] as String? ?? '',
    );
  }

  Map<String, dynamic> toUpdateJson() {
    return <String, dynamic>{
      'title': title.trim(),
      'description': description.trim(),
      'event_type': eventType.apiValue,
      'location_name': locationName.trim(),
      'latitude': latitude,
      'longitude': longitude,
      'starts_at': startsAt.toUtc().toIso8601String(),
      'ends_at': endsAt.toUtc().toIso8601String(),
      'qr_token': _normalizeOptionalString(qrToken),
    };
  }

  Map<String, dynamic> toCreateJson({ContentStatus? status}) {
    return <String, dynamic>{
      ...toUpdateJson(),
      'status': (status ?? this.status).apiValue,
    };
  }
}

class AdminFaq {
  final String id;
  final ContentStatus status;
  final AdminAuditFields audit;
  final String question;
  final String answer;
  final int displayOrder;

  AdminFaq({
    this.id = '',
    this.status = ContentStatus.pendenteAprovacao,
    AdminAuditFields? audit,
    required this.question,
    required this.answer,
    this.displayOrder = 0,
  }) : audit = audit ?? AdminAuditFields.empty();

  factory AdminFaq.fromJson(Map<String, dynamic> json) {
    return AdminFaq(
      id: json['id'].toString(),
      status: ContentStatus.fromApi(json['status'] as String),
      audit: AdminAuditFields.fromJson(json),
      question: json['question'] as String,
      answer: json['answer'] as String,
      displayOrder: (json['display_order'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toUpdateJson() {
    return <String, dynamic>{
      'question': question.trim(),
      'answer': answer.trim(),
      'display_order': displayOrder,
    };
  }

  Map<String, dynamic> toCreateJson({ContentStatus? status}) {
    return <String, dynamic>{
      ...toUpdateJson(),
      'status': (status ?? this.status).apiValue,
    };
  }
}

class AdminQuizOption {
  final String? id;
  final String label;
  final int displayOrder;
  final int weightFrontendMobile;
  final int weightBackendDados;
  final int weightInfraIot;
  final int weightFullstack;

  const AdminQuizOption({
    this.id,
    required this.label,
    this.displayOrder = 0,
    this.weightFrontendMobile = 0,
    this.weightBackendDados = 0,
    this.weightInfraIot = 0,
    this.weightFullstack = 0,
  });

  int get totalWeight =>
      weightFrontendMobile +
      weightBackendDados +
      weightInfraIot +
      weightFullstack;

  factory AdminQuizOption.fromJson(Map<String, dynamic> json) {
    return AdminQuizOption(
      id: json['id']?.toString(),
      label: json['label'] as String,
      displayOrder: (json['display_order'] as num?)?.toInt() ?? 0,
      weightFrontendMobile:
          (json['weight_frontend_mobile'] as num?)?.toInt() ?? 0,
      weightBackendDados:
          (json['weight_backend_dados'] as num?)?.toInt() ?? 0,
      weightInfraIot: (json['weight_infra_iot'] as num?)?.toInt() ?? 0,
      weightFullstack: (json['weight_fullstack'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'label': label.trim(),
      'display_order': displayOrder,
      'weight_frontend_mobile': weightFrontendMobile,
      'weight_backend_dados': weightBackendDados,
      'weight_infra_iot': weightInfraIot,
      'weight_fullstack': weightFullstack,
    };
  }
}

class AdminQuizQuestion {
  final String id;
  final ContentStatus status;
  final AdminAuditFields audit;
  final String prompt;
  final int displayOrder;
  final List<AdminQuizOption> options;

  AdminQuizQuestion({
    this.id = '',
    this.status = ContentStatus.pendenteAprovacao,
    AdminAuditFields? audit,
    required this.prompt,
    this.displayOrder = 0,
    required this.options,
  }) : audit = audit ?? AdminAuditFields.empty();

  factory AdminQuizQuestion.fromJson(Map<String, dynamic> json) {
    final rawOptions = json['options'] as List<dynamic>? ?? const <dynamic>[];
    return AdminQuizQuestion(
      id: json['id'].toString(),
      status: ContentStatus.fromApi(json['status'] as String),
      audit: AdminAuditFields.fromJson(json),
      prompt: json['prompt'] as String,
      displayOrder: (json['display_order'] as num?)?.toInt() ?? 0,
      options: rawOptions
          .map(
            (option) => AdminQuizOption.fromJson(
              Map<String, dynamic>.from(option as Map),
            ),
          )
          .toList(),
    );
  }

  Map<String, dynamic> toUpdateJson() {
    return <String, dynamic>{
      'prompt': prompt.trim(),
      'display_order': displayOrder,
      'options': options.map((option) => option.toJson()).toList(),
    };
  }

  Map<String, dynamic> toCreateJson({ContentStatus? status}) {
    return <String, dynamic>{
      ...toUpdateJson(),
      'status': (status ?? this.status).apiValue,
    };
  }
}

class AdminContactMessage {
  final String id;
  final String? sessionId;
  final String? senderName;
  final String? senderEmail;
  final String subject;
  final String message;
  final bool isResolved;
  final String? resolvedBy;
  final DateTime? resolvedAt;
  final DateTime createdAt;

  const AdminContactMessage({
    required this.id,
    this.sessionId,
    this.senderName,
    this.senderEmail,
    required this.subject,
    required this.message,
    required this.isResolved,
    this.resolvedBy,
    this.resolvedAt,
    required this.createdAt,
  });

  factory AdminContactMessage.fromJson(Map<String, dynamic> json) {
    return AdminContactMessage(
      id: json['id'].toString(),
      sessionId: json['session_id']?.toString(),
      senderName: json['sender_name'] as String?,
      senderEmail: json['sender_email'] as String?,
      subject: json['subject'] as String,
      message: json['message'] as String,
      isResolved: json['is_resolved'] as bool? ?? false,
      resolvedBy: json['resolved_by']?.toString(),
      resolvedAt: _parseNullableDateTime(json['resolved_at']),
      createdAt: _parseDateTime(json['created_at']),
    );
  }
}

class AdminManagedUser {
  final String id;
  final String email;
  final String name;
  final AdminRole role;
  final bool isActive;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const AdminManagedUser({
    required this.id,
    required this.email,
    required this.name,
    required this.role,
    required this.isActive,
    this.createdAt,
    this.updatedAt,
  });

  bool get isCoordinator => role == AdminRole.coordenador;

  factory AdminManagedUser.fromJson(Map<String, dynamic> json) {
    return AdminManagedUser(
      id: json['id'].toString(),
      email: json['email'] as String,
      name: json['name'] as String,
      role: AdminRole.fromApi(json['role'] as String),
      isActive: json['is_active'] as bool? ?? true,
      createdAt: _parseNullableDateTime(json['created_at']),
      updatedAt: _parseNullableDateTime(json['updated_at']),
    );
  }
}

class AdminUserCreateRequest {
  final String email;
  final String name;
  final String password;
  final AdminRole role;

  const AdminUserCreateRequest({
    required this.email,
    required this.name,
    required this.password,
    required this.role,
  });

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'email': email.trim(),
      'name': name.trim(),
      'password': password,
      'role': role.apiValue,
    };
  }
}

class AdminUserUpdateRequest {
  final String? name;
  final AdminRole? role;
  final bool? isActive;
  final String? password;

  const AdminUserUpdateRequest({
    this.name,
    this.role,
    this.isActive,
    this.password,
  });

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      if (name != null) 'name': name!.trim(),
      if (role != null) 'role': role!.apiValue,
      if (isActive != null) 'is_active': isActive,
      if (password != null) 'password': password,
    };
  }
}

DateTime? _parseNullableDateTime(Object? raw) {
  if (raw is String && raw.isNotEmpty) {
    return DateTime.tryParse(raw);
  }
  return null;
}

DateTime _parseDateTime(Object? raw) {
  if (raw is String && raw.isNotEmpty) {
    return DateTime.parse(raw);
  }
  throw FormatException('Data/hora inválida: $raw');
}

List<String> _parseStringList(Object? raw) {
  if (raw is List) {
    return raw.map((item) => item.toString()).toList();
  }
  return const <String>[];
}

String? _normalizeOptionalString(String? value) {
  if (value == null) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}
