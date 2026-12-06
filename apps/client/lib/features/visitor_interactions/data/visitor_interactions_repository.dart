import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/cache/cached_result.dart';
import '../../../core/cache/content_cache_storage.dart';
import '../../../core/network/api/api_client.dart';
import 'visitor_interaction_models.dart';

class VisitorInteractionsRepository {
  final ApiClient apiClient;
  final ContentCacheStorage cache;

  const VisitorInteractionsRepository({
    required this.apiClient,
    required this.cache,
  });

  Future<CachedResult<List<QuizQuestion>>> getQuizQuestions() {
    return cache.fetchWithFallback<List<QuizQuestion>>(
      key: 'visitor_interactions:quiz_questions',
      fetcher: () => apiClient.get('/api/v1/quiz/questions'),
      parser: (raw) {
        if (raw is! List<dynamic>) {
          throw FormatException(
            'Expected JSON list for quiz questions, got ${raw.runtimeType}.',
          );
        }
        final questions = raw.map(QuizQuestion.fromJson).toList()
          ..sort((a, b) => a.displayOrder.compareTo(b.displayOrder));
        return List.unmodifiable(questions);
      },
    );
  }

  Future<QuizSubmissionResult> submitQuiz({
    required String sessionId,
    required List<QuizAnswer> answers,
  }) async {
    final raw = await apiClient.post(
      '/api/v1/quiz/submissions',
      data: {
        'session_id': sessionId,
        'answers': answers.map((a) => a.toJson()).toList(growable: false),
      },
    );
    return QuizSubmissionResult.fromJson(raw);
  }

  Future<EventCheckinResult> checkInWithQrCode({
    required String eventId,
    required String sessionId,
    required String qrToken,
  }) async {
    final encodedId = Uri.encodeComponent(eventId);
    final raw = await apiClient.post(
      '/api/v1/events/$encodedId/check-in',
      data: {
        'session_id': sessionId,
        'method': 'qr_code',
        'qr_token': qrToken.trim(),
      },
    );
    return EventCheckinResult.fromJson(raw);
  }

  Future<EventCheckinResult> checkInWithGeolocation({
    required String eventId,
    required String sessionId,
    required double latitude,
    required double longitude,
  }) async {
    final encodedId = Uri.encodeComponent(eventId);
    final raw = await apiClient.post(
      '/api/v1/events/$encodedId/check-in',
      data: {
        'session_id': sessionId,
        'method': 'geolocation',
        'latitude': latitude,
        'longitude': longitude,
      },
    );
    return EventCheckinResult.fromJson(raw);
  }

  Future<SessionHistory> getSessionHistory(
    String sessionId, {
    int limit = 50,
  }) async {
    final encodedId = Uri.encodeComponent(sessionId);
    final raw = await apiClient.get(
      '/api/v1/sessions/$encodedId/history',
      queryParameters: {'limit': limit},
    );
    return SessionHistory.fromJson(raw);
  }

  Future<SessionDeletionSummary> deleteSession(String sessionId) async {
    final encodedId = Uri.encodeComponent(sessionId);
    final raw = await apiClient.delete('/api/v1/sessions/$encodedId');
    return SessionDeletionSummary.fromJson(raw);
  }
}

final visitorInteractionsRepositoryProvider =
    Provider<VisitorInteractionsRepository>(
  (ref) => VisitorInteractionsRepository(
    apiClient: ref.watch(apiClientProvider),
    cache: ref.watch(contentCacheStorageProvider),
  ),
);

final quizQuestionsProvider =
    FutureProvider.autoDispose<CachedResult<List<QuizQuestion>>>((ref) {
  return ref.watch(visitorInteractionsRepositoryProvider).getQuizQuestions();
});

final sessionHistoryProvider =
    FutureProvider.autoDispose.family<SessionHistory, String>((ref, sessionId) {
  return ref
      .watch(visitorInteractionsRepositoryProvider)
      .getSessionHistory(sessionId);
});
