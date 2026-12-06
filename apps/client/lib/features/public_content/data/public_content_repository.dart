import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/cache/cached_result.dart';
import '../../../core/cache/content_cache_storage.dart';
import '../../../core/network/api/api_client.dart';
import 'public_content_models.dart';

class PublicContentRepository {
  final ApiClient apiClient;
  final ContentCacheStorage cache;

  const PublicContentRepository({
    required this.apiClient,
    required this.cache,
  });

  Future<CachedResult<CourseInfo>> getCourseInfo() {
    return cache.fetchWithFallback<CourseInfo>(
      key: 'public_content:course',
      fetcher: () => apiClient.get('/api/v1/course'),
      parser: CourseInfo.fromJson,
    );
  }

  Future<CachedResult<PaginatedResult<CurriculumSubject>>> listCurriculum({
    int? semester,
    int limit = 100,
    int offset = 0,
  }) {
    final query = <String, dynamic>{
      'limit': limit,
      'offset': offset,
      'semester': ?semester,
    };
    return cache.fetchWithFallback<PaginatedResult<CurriculumSubject>>(
      key: 'public_content:curriculum:${semester ?? 'all'}:$limit:$offset',
      fetcher: () => apiClient.get(
        '/api/v1/curriculum',
        queryParameters: query,
      ),
      parser: (json) => PaginatedResult.fromJson(
        json,
        CurriculumSubject.fromJson,
      ),
    );
  }

  Future<CachedResult<PaginatedResult<ProjectItem>>> listProjects({
    String? technology,
    int limit = 20,
    int offset = 0,
  }) {
    final normalizedTech = technology?.trim();
    final query = <String, dynamic>{
      'limit': limit,
      'offset': offset,
      if (normalizedTech != null && normalizedTech.isNotEmpty)
        'technology': normalizedTech,
    };
    return cache.fetchWithFallback<PaginatedResult<ProjectItem>>(
      key: 'public_content:projects:${normalizedTech ?? 'all'}:$limit:$offset',
      fetcher: () => apiClient.get(
        '/api/v1/projects',
        queryParameters: query,
      ),
      parser: (json) => PaginatedResult.fromJson(
        json,
        ProjectItem.fromJson,
      ),
    );
  }

  Future<CachedResult<ProjectItem>> getProjectDetail(String id) {
    final encodedId = Uri.encodeComponent(id);
    return cache.fetchWithFallback<ProjectItem>(
      key: 'public_content:project:$id',
      fetcher: () => apiClient.get('/api/v1/projects/$encodedId'),
      parser: ProjectItem.fromJson,
    );
  }

  Future<CachedResult<PaginatedResult<TestimonialItem>>> listTestimonials({
    String? authorRole,
    int limit = 20,
    int offset = 0,
  }) {
    final normalizedRole = authorRole?.trim();
    final query = <String, dynamic>{
      'limit': limit,
      'offset': offset,
      if (normalizedRole != null && normalizedRole.isNotEmpty)
        'author_role': normalizedRole,
    };
    return cache.fetchWithFallback<PaginatedResult<TestimonialItem>>(
      key:
          'public_content:testimonials:${normalizedRole ?? 'all'}:$limit:$offset',
      fetcher: () => apiClient.get(
        '/api/v1/testimonials',
        queryParameters: query,
      ),
      parser: (json) => PaginatedResult.fromJson(
        json,
        TestimonialItem.fromJson,
      ),
    );
  }

  Future<CachedResult<PaginatedResult<EventItem>>> listEvents({
    bool upcoming = false,
    String? eventType,
    int limit = 20,
    int offset = 0,
  }) {
    final normalizedType = eventType?.trim();
    final query = <String, dynamic>{
      'upcoming': upcoming,
      'limit': limit,
      'offset': offset,
      if (normalizedType != null && normalizedType.isNotEmpty)
        'event_type': normalizedType,
    };
    return cache.fetchWithFallback<PaginatedResult<EventItem>>(
      key:
          'public_content:events:$upcoming:${normalizedType ?? 'all'}:$limit:$offset',
      fetcher: () => apiClient.get(
        '/api/v1/events',
        queryParameters: query,
      ),
      parser: (json) => PaginatedResult.fromJson(
        json,
        EventItem.fromJson,
      ),
    );
  }

  Future<CachedResult<EventItem>> getEventDetail(String id) {
    final encodedId = Uri.encodeComponent(id);
    return cache.fetchWithFallback<EventItem>(
      key: 'public_content:event:$id',
      fetcher: () => apiClient.get('/api/v1/events/$encodedId'),
      parser: EventItem.fromJson,
    );
  }

  Future<CachedResult<PaginatedResult<FaqItem>>> listFaqs({
    int limit = 50,
    int offset = 0,
  }) {
    final query = <String, dynamic>{
      'limit': limit,
      'offset': offset,
    };
    return cache.fetchWithFallback<PaginatedResult<FaqItem>>(
      key: 'public_content:faqs:$limit:$offset',
      fetcher: () => apiClient.get(
        '/api/v1/faqs',
        queryParameters: query,
      ),
      parser: (json) => PaginatedResult.fromJson(
        json,
        FaqItem.fromJson,
      ),
    );
  }

  Future<ContactMessageReceipt> submitContactMessage(
    ContactMessagePayload payload,
  ) async {
    final raw = await apiClient.post(
      '/api/v1/contact-messages',
      data: payload.toJson(),
    );
    return ContactMessageReceipt.fromJson(raw);
  }
}

final publicContentRepositoryProvider = Provider<PublicContentRepository>(
  (ref) => PublicContentRepository(
    apiClient: ref.watch(apiClientProvider),
    cache: ref.watch(contentCacheStorageProvider),
  ),
);
