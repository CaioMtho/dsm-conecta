Map<String, dynamic> _asJsonMap(dynamic raw) {
  if (raw is Map<String, dynamic>) {
    return raw;
  }
  if (raw is Map<Object?, Object?>) {
    return raw.map((key, value) => MapEntry(key.toString(), value));
  }
  throw FormatException('Expected JSON object, got ${raw.runtimeType}.');
}

List<String> _asStringList(dynamic raw) {
  if (raw is! List<dynamic>) {
    return const [];
  }
  return raw
      .where((item) => item != null)
      .map((item) => item.toString())
      .where((item) => item.trim().isNotEmpty)
      .toList(growable: false);
}

String _asString(dynamic raw, {String fallback = ''}) {
  if (raw == null) return fallback;
  return raw.toString();
}

String? _asNullableString(dynamic raw) {
  if (raw == null) return null;
  final text = raw.toString().trim();
  return text.isEmpty ? null : text;
}

int _asInt(dynamic raw, {int fallback = 0}) {
  if (raw is int) return raw;
  if (raw is num) return raw.toInt();
  if (raw is String) return int.tryParse(raw) ?? fallback;
  return fallback;
}

int? _asNullableInt(dynamic raw) {
  if (raw == null) return null;
  if (raw is int) return raw;
  if (raw is num) return raw.toInt();
  if (raw is String) return int.tryParse(raw);
  return null;
}

double? _asNullableDouble(dynamic raw) {
  if (raw == null) return null;
  if (raw is double) return raw;
  if (raw is num) return raw.toDouble();
  if (raw is String) return double.tryParse(raw);
  return null;
}

DateTime? _asNullableDateTime(dynamic raw) {
  if (raw is DateTime) return raw.toUtc();
  if (raw is String && raw.trim().isNotEmpty) {
    return DateTime.tryParse(raw)?.toUtc();
  }
  return null;
}

class PaginatedResult<T> {
  final List<T> items;
  final int total;
  final int limit;
  final int offset;

  const PaginatedResult({
    required this.items,
    required this.total,
    required this.limit,
    required this.offset,
  });

  bool get hasMore => offset + items.length < total;

  factory PaginatedResult.fromJson(
    dynamic raw,
    T Function(Map<String, dynamic> json) itemParser,
  ) {
    final json = _asJsonMap(raw);
    final rawItems = json['items'];
    final parsedItems = rawItems is List<dynamic>
        ? rawItems
            .map((entry) => itemParser(_asJsonMap(entry)))
            .toList(growable: false)
        : <T>[];
    return PaginatedResult<T>(
      items: parsedItems,
      total: _asInt(json['total'], fallback: parsedItems.length),
      limit: _asInt(json['limit'], fallback: parsedItems.length),
      offset: _asInt(json['offset']),
    );
  }
}

class CourseInfo {
  final String id;
  final String slug;
  final String title;
  final String summary;
  final String graduateProfile;
  final int durationSemesters;
  final List<String> shifts;
  final List<String> admissionForms;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const CourseInfo({
    required this.id,
    required this.slug,
    required this.title,
    required this.summary,
    required this.graduateProfile,
    required this.durationSemesters,
    required this.shifts,
    required this.admissionForms,
    this.createdAt,
    this.updatedAt,
  });

  factory CourseInfo.fromJson(dynamic raw) {
    final json = _asJsonMap(raw);
    return CourseInfo(
      id: _asString(json['id']),
      slug: _asString(json['slug']),
      title: _asString(json['title']),
      summary: _asString(json['summary']),
      graduateProfile: _asString(json['graduate_profile']),
      durationSemesters: _asInt(json['duration_semesters'], fallback: 6),
      shifts: _asStringList(json['shifts']),
      admissionForms: _asStringList(json['admission_forms']),
      createdAt: _asNullableDateTime(json['created_at']),
      updatedAt: _asNullableDateTime(json['updated_at']),
    );
  }
}

class CurriculumSubject {
  final String id;
  final String code;
  final String name;
  final int semester;
  final int workloadHours;
  final String description;

  const CurriculumSubject({
    required this.id,
    required this.code,
    required this.name,
    required this.semester,
    required this.workloadHours,
    required this.description,
  });

  factory CurriculumSubject.fromJson(dynamic raw) {
    final json = _asJsonMap(raw);
    return CurriculumSubject(
      id: _asString(json['id']),
      code: _asString(json['code']),
      name: _asString(json['name']),
      semester: _asInt(json['semester'], fallback: 1),
      workloadHours: _asInt(json['workload_hours']),
      description: _asString(json['description']),
    );
  }
}

class ProjectItem {
  final String id;
  final String title;
  final String summary;
  final String description;
  final String? imageUrl;
  final List<String> technologies;
  final String? semesterLabel;
  final List<String> authors;
  final String? repositoryUrl;

  const ProjectItem({
    required this.id,
    required this.title,
    required this.summary,
    required this.description,
    this.imageUrl,
    required this.technologies,
    this.semesterLabel,
    required this.authors,
    this.repositoryUrl,
  });

  factory ProjectItem.fromJson(dynamic raw) {
    final json = _asJsonMap(raw);
    return ProjectItem(
      id: _asString(json['id']),
      title: _asString(json['title']),
      summary: _asString(json['summary']),
      description: _asString(json['description']),
      imageUrl: _asNullableString(json['image_url']),
      technologies: _asStringList(json['technologies']),
      semesterLabel: _asNullableString(json['semester_label']),
      authors: _asStringList(json['authors']),
      repositoryUrl: _asNullableString(json['repository_url']),
    );
  }
}

class TestimonialItem {
  final String id;
  final String authorName;
  final String authorRole;
  final int? graduationYear;
  final String quote;
  final String? photoUrl;

  const TestimonialItem({
    required this.id,
    required this.authorName,
    required this.authorRole,
    this.graduationYear,
    required this.quote,
    this.photoUrl,
  });

  factory TestimonialItem.fromJson(dynamic raw) {
    final json = _asJsonMap(raw);
    return TestimonialItem(
      id: _asString(json['id']),
      authorName: _asString(json['author_name']),
      authorRole: _asString(json['author_role']),
      graduationYear: _asNullableInt(json['graduation_year']),
      quote: _asString(json['quote']),
      photoUrl: _asNullableString(json['photo_url']),
    );
  }
}

class EventItem {
  final String id;
  final String title;
  final String description;
  final String eventType;
  final String locationName;
  final double? latitude;
  final double? longitude;
  final DateTime startsAt;
  final DateTime? endsAt;

  const EventItem({
    required this.id,
    required this.title,
    required this.description,
    required this.eventType,
    required this.locationName,
    this.latitude,
    this.longitude,
    required this.startsAt,
    this.endsAt,
  });

  factory EventItem.fromJson(dynamic raw) {
    final json = _asJsonMap(raw);
    return EventItem(
      id: _asString(json['id']),
      title: _asString(json['title']),
      description: _asString(json['description']),
      eventType: _asString(json['event_type']),
      locationName: _asString(json['location_name']),
      latitude: _asNullableDouble(json['latitude']),
      longitude: _asNullableDouble(json['longitude']),
      startsAt: _asNullableDateTime(json['starts_at']) ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      endsAt: _asNullableDateTime(json['ends_at']),
    );
  }
}

class FaqItem {
  final String id;
  final String question;
  final String answer;
  final int displayOrder;

  const FaqItem({
    required this.id,
    required this.question,
    required this.answer,
    required this.displayOrder,
  });

  factory FaqItem.fromJson(dynamic raw) {
    final json = _asJsonMap(raw);
    return FaqItem(
      id: _asString(json['id']),
      question: _asString(json['question']),
      answer: _asString(json['answer']),
      displayOrder: _asInt(json['display_order']),
    );
  }
}

class ContactMessagePayload {
  final String? sessionId;
  final String? senderName;
  final String? senderEmail;
  final String subject;
  final String message;

  const ContactMessagePayload({
    this.sessionId,
    this.senderName,
    this.senderEmail,
    required this.subject,
    required this.message,
  });

  Map<String, dynamic> toJson() {
    final map = <String, dynamic>{
      'subject': subject.trim(),
      'message': message.trim(),
    };
    final normalizedSession = sessionId?.trim();
    if (normalizedSession != null && normalizedSession.isNotEmpty) {
      map['session_id'] = normalizedSession;
    }
    final normalizedName = senderName?.trim();
    if (normalizedName != null && normalizedName.isNotEmpty) {
      map['sender_name'] = normalizedName;
    }
    final normalizedEmail = senderEmail?.trim();
    if (normalizedEmail != null && normalizedEmail.isNotEmpty) {
      map['sender_email'] = normalizedEmail;
    }
    return map;
  }
}

class ContactMessageReceipt {
  final String id;
  final DateTime createdAt;
  final String status;

  const ContactMessageReceipt({
    required this.id,
    required this.createdAt,
    required this.status,
  });

  factory ContactMessageReceipt.fromJson(dynamic raw) {
    final json = _asJsonMap(raw);
    return ContactMessageReceipt(
      id: _asString(json['id']),
      createdAt: _asNullableDateTime(json['created_at']) ??
          DateTime.now().toUtc(),
      status: _asString(json['status'], fallback: 'received'),
    );
  }
}
