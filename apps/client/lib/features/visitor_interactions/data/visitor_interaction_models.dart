import '../../../core/network/api/api_exceptions.dart';

Map<String, dynamic> _asJsonMap(dynamic raw) {
  if (raw is Map<String, dynamic>) {
    return raw;
  }
  if (raw is Map<Object?, Object?>) {
    return raw.map((key, value) => MapEntry(key.toString(), value));
  }
  throw FormatException('Expected JSON object, got ${raw.runtimeType}.');
}

String _asString(dynamic raw, {String fallback = ''}) {
  if (raw == null) return fallback;
  return raw.toString();
}

int _asInt(dynamic raw, {int fallback = 0}) {
  if (raw is int) return raw;
  if (raw is num) return raw.toInt();
  if (raw is String) return int.tryParse(raw) ?? fallback;
  return fallback;
}

double? _asNullableDouble(dynamic raw) {
  if (raw == null) return null;
  if (raw is double) return raw;
  if (raw is num) return raw.toDouble();
  if (raw is String) return double.tryParse(raw);
  return null;
}

DateTime _asDateTime(dynamic raw) {
  if (raw is DateTime) return raw.toUtc();
  if (raw is String && raw.trim().isNotEmpty) {
    return DateTime.tryParse(raw)?.toUtc() ??
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
  }
  return DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
}

Map<String, int> _asIntMap(dynamic raw) {
  if (raw is! Map<Object?, Object?>) return const {};
  return raw.map((key, value) => MapEntry(key.toString(), _asInt(value)));
}

Map<String, double> _asDoubleMap(dynamic raw) {
  if (raw is! Map<Object?, Object?>) return const {};
  return raw.map(
    (key, value) => MapEntry(key.toString(), _asNullableDouble(value) ?? 0.0),
  );
}

class QuizOption {
  final String id;
  final String label;
  final int displayOrder;

  const QuizOption({
    required this.id,
    required this.label,
    required this.displayOrder,
  });

  factory QuizOption.fromJson(dynamic raw) {
    final json = _asJsonMap(raw);
    return QuizOption(
      id: _asString(json['id']),
      label: _asString(json['label']),
      displayOrder: _asInt(json['display_order']),
    );
  }
}

class QuizQuestion {
  final String id;
  final String prompt;
  final int displayOrder;
  final List<QuizOption> options;

  const QuizQuestion({
    required this.id,
    required this.prompt,
    required this.displayOrder,
    required this.options,
  });

  factory QuizQuestion.fromJson(dynamic raw) {
    final json = _asJsonMap(raw);
    final rawOptions = json['options'];
    final parsedOptions = rawOptions is List<dynamic>
        ? rawOptions.map(QuizOption.fromJson).toList()
        : <QuizOption>[];
    parsedOptions.sort((a, b) => a.displayOrder.compareTo(b.displayOrder));
    return QuizQuestion(
      id: _asString(json['id']),
      prompt: _asString(json['prompt']),
      displayOrder: _asInt(json['display_order']),
      options: List.unmodifiable(parsedOptions),
    );
  }
}

class QuizAnswer {
  final String questionId;
  final String optionId;

  const QuizAnswer({
    required this.questionId,
    required this.optionId,
  });

  Map<String, dynamic> toJson() {
    return {
      'question_id': questionId,
      'option_id': optionId,
    };
  }
}

class QuizSubmissionResult {
  final String submissionId;
  final String sessionId;
  final String dominantProfile;
  final String profileTitle;
  final String profileDescription;
  final Map<String, int> scores;
  final Map<String, double> percentages;
  final String disclaimer;
  final DateTime submittedAt;

  const QuizSubmissionResult({
    required this.submissionId,
    required this.sessionId,
    required this.dominantProfile,
    required this.profileTitle,
    required this.profileDescription,
    required this.scores,
    required this.percentages,
    required this.disclaimer,
    required this.submittedAt,
  });

  factory QuizSubmissionResult.fromJson(dynamic raw) {
    final json = _asJsonMap(raw);
    return QuizSubmissionResult(
      submissionId: _asString(json['submission_id']),
      sessionId: _asString(json['session_id']),
      dominantProfile: _asString(json['dominant_profile']),
      profileTitle: _asString(json['profile_title']),
      profileDescription: _asString(json['profile_description']),
      scores: _asIntMap(json['scores']),
      percentages: _asDoubleMap(json['percentages']),
      disclaimer: _asString(
        json['disclaimer'],
        fallback:
            'Este resultado tem caráter exclusivamente orientativo e não produz qualquer efeito sobre o processo seletivo do curso.',
      ),
      submittedAt: _asDateTime(json['submitted_at']),
    );
  }
}

class EventCheckinResult {
  final String checkinId;
  final String eventId;
  final String sessionId;
  final String method;
  final double? distanceMeters;
  final DateTime checkedInAt;

  const EventCheckinResult({
    required this.checkinId,
    required this.eventId,
    required this.sessionId,
    required this.method,
    this.distanceMeters,
    required this.checkedInAt,
  });

  factory EventCheckinResult.fromJson(dynamic raw) {
    final json = _asJsonMap(raw);
    return EventCheckinResult(
      checkinId: _asString(json['checkin_id']),
      eventId: _asString(json['event_id']),
      sessionId: _asString(json['session_id']),
      method: _asString(json['method']),
      distanceMeters: _asNullableDouble(json['distance_meters']),
      checkedInAt: _asDateTime(json['checked_in_at']),
    );
  }
}

class SessionTelemetryItem {
  final String eventId;
  final DateTime timestamp;
  final String source;
  final String category;
  final Map<String, dynamic> payload;

  const SessionTelemetryItem({
    required this.eventId,
    required this.timestamp,
    required this.source,
    required this.category,
    required this.payload,
  });

  factory SessionTelemetryItem.fromJson(dynamic raw) {
    final json = _asJsonMap(raw);
    final rawPayload = json['payload'];
    return SessionTelemetryItem(
      eventId: _asString(json['event_id']),
      timestamp: _asDateTime(json['timestamp']),
      source: _asString(json['source']),
      category: _asString(json['category']),
      payload: rawPayload is Map<Object?, Object?>
          ? _asJsonMap(rawPayload)
          : const {},
    );
  }
}

class SessionCheckinItem {
  final String checkinId;
  final String eventId;
  final String eventTitle;
  final String method;
  final DateTime checkedInAt;

  const SessionCheckinItem({
    required this.checkinId,
    required this.eventId,
    required this.eventTitle,
    required this.method,
    required this.checkedInAt,
  });

  factory SessionCheckinItem.fromJson(dynamic raw) {
    final json = _asJsonMap(raw);
    return SessionCheckinItem(
      checkinId: _asString(json['checkin_id']),
      eventId: _asString(json['event_id']),
      eventTitle: _asString(json['event_title']),
      method: _asString(json['method']),
      checkedInAt: _asDateTime(json['checked_in_at']),
    );
  }
}

class SessionQuizItem {
  final String submissionId;
  final String dominantProfile;
  final Map<String, double> percentages;
  final DateTime submittedAt;

  const SessionQuizItem({
    required this.submissionId,
    required this.dominantProfile,
    required this.percentages,
    required this.submittedAt,
  });

  factory SessionQuizItem.fromJson(dynamic raw) {
    final json = _asJsonMap(raw);
    return SessionQuizItem(
      submissionId: _asString(json['submission_id']),
      dominantProfile: _asString(json['dominant_profile']),
      percentages: _asDoubleMap(json['percentages']),
      submittedAt: _asDateTime(json['submitted_at']),
    );
  }
}

class SessionHistory {
  final String sessionId;
  final List<SessionTelemetryItem> telemetryEvents;
  final List<SessionCheckinItem> eventCheckins;
  final List<SessionQuizItem> quizSubmissions;

  const SessionHistory({
    required this.sessionId,
    required this.telemetryEvents,
    required this.eventCheckins,
    required this.quizSubmissions,
  });

  int get totalInteractions =>
      telemetryEvents.length + eventCheckins.length + quizSubmissions.length;

  factory SessionHistory.fromJson(dynamic raw) {
    final json = _asJsonMap(raw);
    final rawTelemetry = json['telemetry_events'];
    final rawCheckins = json['event_checkins'];
    final rawQuizzes = json['quiz_submissions'];
    return SessionHistory(
      sessionId: _asString(json['session_id']),
      telemetryEvents: rawTelemetry is List<dynamic>
          ? rawTelemetry
              .map(SessionTelemetryItem.fromJson)
              .toList(growable: false)
          : const [],
      eventCheckins: rawCheckins is List<dynamic>
          ? rawCheckins
              .map(SessionCheckinItem.fromJson)
              .toList(growable: false)
          : const [],
      quizSubmissions: rawQuizzes is List<dynamic>
          ? rawQuizzes.map(SessionQuizItem.fromJson).toList(growable: false)
          : const [],
    );
  }
}

class SessionDeletionSummary {
  final String sessionId;
  final int telemetryEvents;
  final int eventCheckins;
  final int quizSubmissions;
  final int unlinkedContactMessages;

  const SessionDeletionSummary({
    required this.sessionId,
    required this.telemetryEvents,
    required this.eventCheckins,
    required this.quizSubmissions,
    required this.unlinkedContactMessages,
  });

  int get totalDeleted =>
      telemetryEvents +
      eventCheckins +
      quizSubmissions +
      unlinkedContactMessages;

  factory SessionDeletionSummary.fromJson(dynamic raw) {
    final json = _asJsonMap(raw);
    final deleted = json['deleted'] is Map<Object?, Object?>
        ? _asJsonMap(json['deleted'])
        : const <String, dynamic>{};
    return SessionDeletionSummary(
      sessionId: _asString(json['session_id']),
      telemetryEvents: _asInt(deleted['telemetry_events']),
      eventCheckins: _asInt(deleted['event_checkins']),
      quizSubmissions: _asInt(deleted['quiz_submissions']),
      unlinkedContactMessages: _asInt(deleted['unlinked_contact_messages']),
    );
  }
}

String mapCheckinErrorMessage(Object error) {
  if (error is NetworkOfflineException) {
    return 'Sem conexão com a internet. Conecte-se para registrar sua presença no evento.';
  }
  if (error is ConflictException) {
    return 'Presença já registrada nesta sessão para este evento.';
  }
  if (error is NotFoundException) {
    return 'Evento não encontrado ou indisponível para check-in.';
  }
  if (error is ValidationException) {
    if (error.code == 'invalid_qr_token') {
      return 'Código QR inválido para este evento. Verifique o código e tente novamente.';
    }
    if (error.code == 'event_outside_time_window') {
      return 'O check-in só é permitido durante o horário oficial do evento.';
    }
    if (error.code == 'event_geolocation_unavailable') {
      return 'Este evento não possui coordenadas geográficas cadastradas. Utilize o check-in por QR Code.';
    }
    if (error.code == 'outside_geofence') {
      final details = error.details;
      double? distance;
      double maxDistance = 150.0;
      if (details is Map<Object?, Object?>) {
        distance = _asNullableDouble(details['distance_meters']);
        maxDistance = _asNullableDouble(details['max_distance_meters']) ?? 150.0;
      }
      if (distance != null) {
        return 'Você está fora do raio permitido de ${maxDistance.round()} metros do evento (distância estimada: ${distance.ceil()} m). Aproxime-se do local ou utilize o QR Code.';
      }
      return 'Você está fora do raio permitido de ${maxDistance.round()} metros do evento. Aproxime-se do local ou utilize o QR Code.';
    }
    return error.message;
  }
  if (error is ApiException) {
    return error.message;
  }
  return 'Não foi possível registrar sua presença agora. Tente novamente.';
}

String quizProfileDisplayLabel(String key) {
  return switch (key) {
    'frontend_mobile' => 'Front-end & Mobile',
    'backend_dados' => 'Back-end & Dados',
    'infra_iot' => 'Infraestrutura & IoT',
    'fullstack' => 'Full-Stack Multiplataforma',
    _ => key,
  };
}
