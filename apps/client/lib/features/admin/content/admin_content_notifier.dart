import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api/api_exceptions.dart';
import 'admin_content_models.dart';
import 'admin_content_repository.dart';

class AdminContentState {
  static const Object _sentinel = Object();

  final AdminContentResource selectedResource;
  final ContentStatus? statusFilter;
  final List<Object> items;
  final int total;
  final int limit;
  final int offset;
  final int pendingCount;
  final bool isLoading;
  final bool isSubmitting;
  final String? errorMessage;
  final String? feedbackMessage;

  const AdminContentState({
    this.selectedResource = AdminContentResource.course,
    this.statusFilter,
    this.items = const <Object>[],
    this.total = 0,
    this.limit = 20,
    this.offset = 0,
    this.pendingCount = 0,
    this.isLoading = false,
    this.isSubmitting = false,
    this.errorMessage,
    this.feedbackMessage,
  });

  bool get hasPrevious => offset > 0;
  bool get hasNext => offset + items.length < total;
  int get currentPage => limit <= 0 ? 1 : (offset ~/ limit) + 1;
  int get totalPages => total <= 0 || limit <= 0 ? 1 : ((total - 1) ~/ limit) + 1;

  AdminContentState copyWith({
    AdminContentResource? selectedResource,
    Object? statusFilter = _sentinel,
    List<Object>? items,
    int? total,
    int? limit,
    int? offset,
    int? pendingCount,
    bool? isLoading,
    bool? isSubmitting,
    Object? errorMessage = _sentinel,
    Object? feedbackMessage = _sentinel,
  }) {
    return AdminContentState(
      selectedResource: selectedResource ?? this.selectedResource,
      statusFilter: identical(statusFilter, _sentinel)
          ? this.statusFilter
          : statusFilter as ContentStatus?,
      items: items ?? this.items,
      total: total ?? this.total,
      limit: limit ?? this.limit,
      offset: offset ?? this.offset,
      pendingCount: pendingCount ?? this.pendingCount,
      isLoading: isLoading ?? this.isLoading,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      errorMessage: identical(errorMessage, _sentinel)
          ? this.errorMessage
          : errorMessage as String?,
      feedbackMessage: identical(feedbackMessage, _sentinel)
          ? this.feedbackMessage
          : feedbackMessage as String?,
    );
  }
}

class AdminContentNotifier extends StateNotifier<AdminContentState> {
  final AdminContentRepository repository;
  int _requestSeq = 0;

  AdminContentNotifier({required this.repository})
      : super(const AdminContentState());

  Future<void> load() async {
    final seq = ++_requestSeq;
    final resource = state.selectedResource;
    final status = state.statusFilter;
    final limit = state.limit;
    final offset = state.offset;

    state = state.copyWith(isLoading: true, errorMessage: null);

    try {
      final pageFuture = _fetchPage(
        resource: resource,
        status: status,
        limit: limit,
        offset: offset,
      );
      final pendingFuture = repository.countPendingApproval(resource);

      final results = await Future.wait<Object>([pageFuture, pendingFuture]);
      final page = results[0] as AdminPage<Object>;
      final pendingCount = results[1] as int;
      if (!mounted || seq != _requestSeq) return;

      state = state.copyWith(
        items: List<Object>.unmodifiable(page.items),
        total: page.total,
        limit: page.limit,
        offset: page.offset,
        pendingCount: pendingCount,
        isLoading: false,
        errorMessage: null,
      );
    } on ApiException catch (error) {
      if (!mounted || seq != _requestSeq) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: error.message,
      );
    } catch (_) {
      if (!mounted || seq != _requestSeq) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Não foi possível carregar o conteúdo.',
      );
    }
  }

  Future<void> selectResource(AdminContentResource resource) async {
    if (resource == state.selectedResource) return;
    state = state.copyWith(
      selectedResource: resource,
      offset: 0,
      items: const <Object>[],
      total: 0,
      pendingCount: 0,
      errorMessage: null,
      feedbackMessage: null,
    );
    await load();
  }

  Future<void> selectStatusFilter(ContentStatus? status) async {
    if (status == state.statusFilter) return;
    state = state.copyWith(
      statusFilter: status,
      offset: 0,
      errorMessage: null,
      feedbackMessage: null,
    );
    await load();
  }

  Future<void> nextPage() async {
    if (!state.hasNext || state.isLoading) return;
    state = state.copyWith(offset: state.offset + state.limit);
    await load();
  }

  Future<void> previousPage() async {
    if (!state.hasPrevious || state.isLoading) return;
    final nextOffset = (state.offset - state.limit).clamp(0, state.total);
    state = state.copyWith(offset: nextOffset);
    await load();
  }

  Future<bool> createItem(Object item) async {
    state = state.copyWith(
      isSubmitting: true,
      errorMessage: null,
      feedbackMessage: null,
    );

    try {
      await _dispatchCreate(item);
      if (!mounted) return false;
      state = state.copyWith(
        isSubmitting: false,
        feedbackMessage: 'Item criado com sucesso.',
      );
      await load();
      return true;
    } on ApiException catch (error) {
      if (!mounted) return false;
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: error.message,
      );
      return false;
    } catch (_) {
      if (!mounted) return false;
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: 'Não foi possível criar o item.',
      );
      return false;
    }
  }

  Future<bool> updateItem(String id, Object item) async {
    state = state.copyWith(
      isSubmitting: true,
      errorMessage: null,
      feedbackMessage: null,
    );

    try {
      await _dispatchUpdate(id, item);
      if (!mounted) return false;
      state = state.copyWith(
        isSubmitting: false,
        feedbackMessage: 'Item atualizado com sucesso.',
      );
      await load();
      return true;
    } on ApiException catch (error) {
      if (!mounted) return false;
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: error.message,
      );
      return false;
    } catch (_) {
      if (!mounted) return false;
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: 'Não foi possível atualizar o item.',
      );
      return false;
    }
  }

  Future<bool> updateStatus(String id, ContentStatus status) async {
    state = state.copyWith(
      isSubmitting: true,
      errorMessage: null,
      feedbackMessage: null,
    );

    try {
      await repository.updateContentStatus(
        state.selectedResource,
        id,
        status,
      );
      if (!mounted) return false;
      final shouldStepBack = state.items.length == 1 &&
          state.offset > 0 &&
          state.statusFilter != null &&
          state.statusFilter != status;
      final adjustedOffset = shouldStepBack
          ? (state.offset - state.limit).clamp(0, state.offset)
          : state.offset;
      state = state.copyWith(
        offset: adjustedOffset,
        isSubmitting: false,
        feedbackMessage: 'Status atualizado para ${status.label}.',
      );
      await load();
      return true;
    } on ApiException catch (error) {
      if (!mounted) return false;
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: error.message,
      );
      return false;
    } catch (_) {
      if (!mounted) return false;
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: 'Não foi possível atualizar o status.',
      );
      return false;
    }
  }

  Future<bool> deleteItem(String id) async {
    state = state.copyWith(
      isSubmitting: true,
      errorMessage: null,
      feedbackMessage: null,
    );

    try {
      await repository.deleteContent(state.selectedResource, id);
      if (!mounted) return false;
      final adjustedOffset = state.items.length == 1 && state.offset > 0
          ? (state.offset - state.limit).clamp(0, state.total)
          : state.offset;
      state = state.copyWith(
        offset: adjustedOffset,
        isSubmitting: false,
        feedbackMessage: 'Item excluído com sucesso.',
      );
      await load();
      return true;
    } on ApiException catch (error) {
      if (!mounted) return false;
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: error.message,
      );
      return false;
    } catch (_) {
      if (!mounted) return false;
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: 'Não foi possível excluir o item.',
      );
      return false;
    }
  }

  void clearMessages() {
    if (state.errorMessage != null || state.feedbackMessage != null) {
      state = state.copyWith(errorMessage: null, feedbackMessage: null);
    }
  }

  Future<AdminPage<Object>> _fetchPage({
    required AdminContentResource resource,
    required ContentStatus? status,
    required int limit,
    required int offset,
  }) async {
    return switch (resource) {
      AdminContentResource.course =>
        await repository.listCourses(status: status, limit: limit, offset: offset),
      AdminContentResource.curriculum => await repository.listCurriculum(
          status: status,
          limit: limit,
          offset: offset,
        ),
      AdminContentResource.projects =>
        await repository.listProjects(status: status, limit: limit, offset: offset),
      AdminContentResource.testimonials => await repository.listTestimonials(
          status: status,
          limit: limit,
          offset: offset,
        ),
      AdminContentResource.events =>
        await repository.listEvents(status: status, limit: limit, offset: offset),
      AdminContentResource.faqs =>
        await repository.listFaqs(status: status, limit: limit, offset: offset),
      AdminContentResource.quizQuestions => await repository.listQuizQuestions(
          status: status,
          limit: limit,
          offset: offset,
        ),
    };
  }

  Future<Object> _dispatchCreate(Object item) {
    return switch (item) {
      final AdminCourseInfo course => repository.createCourse(course),
      final AdminCurriculumSubject subject =>
        repository.createCurriculum(subject),
      final AdminProject project => repository.createProject(project),
      final AdminTestimonial testimonial =>
        repository.createTestimonial(testimonial),
      final AdminEvent event => repository.createEvent(event),
      final AdminFaq faq => repository.createFaq(faq),
      final AdminQuizQuestion question =>
        repository.createQuizQuestion(question),
      _ => throw ArgumentError('Tipo de conteúdo não suportado: $item'),
    };
  }

  Future<Object> _dispatchUpdate(String id, Object item) {
    return switch (item) {
      final AdminCourseInfo course => repository.updateCourse(id, course),
      final AdminCurriculumSubject subject =>
        repository.updateCurriculum(id, subject),
      final AdminProject project => repository.updateProject(id, project),
      final AdminTestimonial testimonial =>
        repository.updateTestimonial(id, testimonial),
      final AdminEvent event => repository.updateEvent(id, event),
      final AdminFaq faq => repository.updateFaq(id, faq),
      final AdminQuizQuestion question =>
        repository.updateQuizQuestion(id, question),
      _ => throw ArgumentError('Tipo de conteúdo não suportado: $item'),
    };
  }
}

final adminContentNotifierProvider = StateNotifierProvider.autoDispose<
    AdminContentNotifier, AdminContentState>((ref) {
  return AdminContentNotifier(
    repository: ref.watch(adminContentRepositoryProvider),
  );
});
