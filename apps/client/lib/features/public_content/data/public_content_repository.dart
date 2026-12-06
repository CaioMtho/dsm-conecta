import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/cache/cached_result.dart';
import '../../../core/cache/content_cache_storage.dart';
import '../../../core/network/api/api_client.dart';
import '../../../core/network/api/api_exceptions.dart';
import 'public_content_models.dart';

class PublicContentRepository {
  static const String _curriculumAllCacheKey =
      'public_content:curriculum:all:100:0';
  static const String _projectsAllCacheKey =
      'public_content:projects:all:20:0';
  static const String _testimonialsAllCacheKey =
      'public_content:testimonials:all:20:0';
  static const String _eventsAllCacheKey =
      'public_content:events:false:all:20:0';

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
  }) async {
    final query = <String, dynamic>{
      'limit': limit,
      'offset': offset,
      'semester': ?semester,
    };
    try {
      return await cache.fetchWithFallback<PaginatedResult<CurriculumSubject>>(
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
    } on NetworkOfflineException {
      if (semester == null || offset > 0) rethrow;
      final fallback = await _readCachedPaginated<CurriculumSubject>(
        _curriculumAllCacheKey,
        CurriculumSubject.fromJson,
      );
      if (fallback == null) rethrow;
      final filtered = fallback.data.items
          .where((item) => item.semester == semester)
          .toList(growable: false);
      return CachedResult(
        data: PaginatedResult(
          items: filtered,
          total: filtered.length,
          limit: limit,
          offset: offset,
        ),
        isFromCache: true,
        cachedAt: fallback.cachedAt,
      );
    }
  }

  Future<CachedResult<PaginatedResult<ProjectItem>>> listProjects({
    String? technology,
    int limit = 20,
    int offset = 0,
  }) async {
    final normalizedTech = technology?.trim();
    final cacheTech = normalizedTech?.toLowerCase();
    final query = <String, dynamic>{
      'limit': limit,
      'offset': offset,
      if (normalizedTech != null && normalizedTech.isNotEmpty)
        'technology': normalizedTech,
    };
    try {
      return await cache.fetchWithFallback<PaginatedResult<ProjectItem>>(
        key: 'public_content:projects:${cacheTech ?? 'all'}:$limit:$offset',
        fetcher: () => apiClient.get(
          '/api/v1/projects',
          queryParameters: query,
        ),
        parser: (json) => PaginatedResult.fromJson(
          json,
          ProjectItem.fromJson,
        ),
      );
    } on NetworkOfflineException {
      if (cacheTech == null || cacheTech.isEmpty || offset > 0) rethrow;
      final fallback = await _readCachedPaginated<ProjectItem>(
        _projectsAllCacheKey,
        ProjectItem.fromJson,
      );
      if (fallback == null) rethrow;
      final filtered = fallback.data.items
          .where(
            (project) => project.technologies.any(
              (tech) => tech.trim().toLowerCase() == cacheTech,
            ),
          )
          .toList(growable: false);
      return CachedResult(
        data: PaginatedResult(
          items: filtered,
          total: filtered.length,
          limit: limit,
          offset: offset,
        ),
        isFromCache: true,
        cachedAt: fallback.cachedAt,
      );
    }
  }

  Future<CachedResult<ProjectItem>> getProjectDetail(String id) async {
    final encodedId = Uri.encodeComponent(id);
    try {
      return await cache.fetchWithFallback<ProjectItem>(
        key: 'public_content:project:$id',
        fetcher: () => apiClient.get('/api/v1/projects/$encodedId'),
        parser: ProjectItem.fromJson,
      );
    } on NetworkOfflineException {
      final fallback = await _readCachedPaginated<ProjectItem>(
        _projectsAllCacheKey,
        ProjectItem.fromJson,
      );
      if (fallback == null) rethrow;
      for (final item in fallback.data.items) {
        if (item.id == id) {
          return CachedResult(
            data: item,
            isFromCache: true,
            cachedAt: fallback.cachedAt,
          );
        }
      }
      rethrow;
    }
  }

  Future<CachedResult<PaginatedResult<TestimonialItem>>> listTestimonials({
    String? authorRole,
    int limit = 20,
    int offset = 0,
  }) async {
    final normalizedRole = authorRole?.trim();
    final query = <String, dynamic>{
      'limit': limit,
      'offset': offset,
      if (normalizedRole != null && normalizedRole.isNotEmpty)
        'author_role': normalizedRole,
    };
    try {
      return await cache.fetchWithFallback<PaginatedResult<TestimonialItem>>(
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
    } on NetworkOfflineException {
      if (normalizedRole == null || normalizedRole.isEmpty || offset > 0) {
        rethrow;
      }
      final fallback = await _readCachedPaginated<TestimonialItem>(
        _testimonialsAllCacheKey,
        TestimonialItem.fromJson,
      );
      if (fallback == null) rethrow;
      final filtered = fallback.data.items
          .where((item) => item.authorRole == normalizedRole)
          .toList(growable: false);
      return CachedResult(
        data: PaginatedResult(
          items: filtered,
          total: filtered.length,
          limit: limit,
          offset: offset,
        ),
        isFromCache: true,
        cachedAt: fallback.cachedAt,
      );
    }
  }

  Future<CachedResult<PaginatedResult<EventItem>>> listEvents({
    bool upcoming = false,
    String? eventType,
    int limit = 20,
    int offset = 0,
  }) async {
    final normalizedType = eventType?.trim();
    final query = <String, dynamic>{
      'upcoming': upcoming,
      'limit': limit,
      'offset': offset,
      if (normalizedType != null && normalizedType.isNotEmpty)
        'event_type': normalizedType,
    };
    try {
      return await cache.fetchWithFallback<PaginatedResult<EventItem>>(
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
    } on NetworkOfflineException {
      if ((!upcoming && (normalizedType == null || normalizedType.isEmpty)) ||
          offset > 0) {
        rethrow;
      }
      final fallback = await _readCachedPaginated<EventItem>(
        _eventsAllCacheKey,
        EventItem.fromJson,
      );
      if (fallback == null) rethrow;
      final nowUtc = DateTime.now().toUtc();
      final filtered = fallback.data.items.where((event) {
        if (normalizedType != null &&
            normalizedType.isNotEmpty &&
            event.eventType != normalizedType) {
          return false;
        }
        if (upcoming) {
          final referenceEnd = event.endsAt ?? event.startsAt;
          if (referenceEnd.isBefore(nowUtc)) {
            return false;
          }
        }
        return true;
      }).toList(growable: false);
      return CachedResult(
        data: PaginatedResult(
          items: filtered,
          total: filtered.length,
          limit: limit,
          offset: offset,
        ),
        isFromCache: true,
        cachedAt: fallback.cachedAt,
      );
    }
  }

  Future<CachedResult<EventItem>> getEventDetail(String id) async {
    final encodedId = Uri.encodeComponent(id);
    try {
      return await cache.fetchWithFallback<EventItem>(
        key: 'public_content:event:$id',
        fetcher: () => apiClient.get('/api/v1/events/$encodedId'),
        parser: EventItem.fromJson,
      );
    } on NetworkOfflineException {
      final fallback = await _readCachedPaginated<EventItem>(
        _eventsAllCacheKey,
        EventItem.fromJson,
      );
      if (fallback == null) rethrow;
      for (final item in fallback.data.items) {
        if (item.id == id) {
          return CachedResult(
            data: item,
            isFromCache: true,
            cachedAt: fallback.cachedAt,
          );
        }
      }
      rethrow;
    }
  }

  Future<CachedResult<PaginatedResult<FaqItem>>> listFaqs({
    int limit = 100,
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

  Future<CachedResult<PaginatedResult<T>>?> _readCachedPaginated<T>(
    String key,
    T Function(dynamic raw) itemParser,
  ) async {
    final entry = await cache.get(key);
    if (entry == null) return null;
    try {
      final parsed = PaginatedResult.fromJson(entry.data, itemParser);
      return CachedResult(
        data: parsed,
        isFromCache: true,
        cachedAt: entry.cachedAt,
      );
    } catch (_) {
      return null;
    }
  }
}

final publicContentRepositoryProvider = Provider<PublicContentRepository>(
  (ref) => PublicContentRepository(
    apiClient: ref.watch(apiClientProvider),
    cache: ref.watch(contentCacheStorageProvider),
  ),
);
