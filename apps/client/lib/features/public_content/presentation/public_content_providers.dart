import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/cache/cached_result.dart';
import '../data/public_content_models.dart';
import '../data/public_content_repository.dart';

typedef EventsQuery = ({bool upcoming, String? eventType});

final courseInfoProvider =
    FutureProvider.autoDispose<CachedResult<CourseInfo>>((ref) {
  return ref.watch(publicContentRepositoryProvider).getCourseInfo();
});

final curriculumProvider = FutureProvider.autoDispose
    .family<CachedResult<PaginatedResult<CurriculumSubject>>, int?>(
  (ref, semester) {
    return ref
        .watch(publicContentRepositoryProvider)
        .listCurriculum(semester: semester);
  },
);

final projectsProvider = FutureProvider.autoDispose
    .family<CachedResult<PaginatedResult<ProjectItem>>, String?>(
  (ref, technology) {
    return ref
        .watch(publicContentRepositoryProvider)
        .listProjects(technology: technology);
  },
);

final projectDetailProvider =
    FutureProvider.autoDispose.family<CachedResult<ProjectItem>, String>(
  (ref, id) {
    return ref.watch(publicContentRepositoryProvider).getProjectDetail(id);
  },
);

final testimonialsProvider = FutureProvider.autoDispose
    .family<CachedResult<PaginatedResult<TestimonialItem>>, String?>(
  (ref, authorRole) {
    return ref
        .watch(publicContentRepositoryProvider)
        .listTestimonials(authorRole: authorRole);
  },
);

final eventsProvider = FutureProvider.autoDispose
    .family<CachedResult<PaginatedResult<EventItem>>, EventsQuery>(
  (ref, query) {
    return ref.watch(publicContentRepositoryProvider).listEvents(
          upcoming: query.upcoming,
          eventType: query.eventType,
        );
  },
);

final eventDetailProvider =
    FutureProvider.autoDispose.family<CachedResult<EventItem>, String>(
  (ref, id) {
    return ref.watch(publicContentRepositoryProvider).getEventDetail(id);
  },
);

final faqsProvider =
    FutureProvider.autoDispose<CachedResult<PaginatedResult<FaqItem>>>((ref) {
  return ref.watch(publicContentRepositoryProvider).listFaqs();
});
