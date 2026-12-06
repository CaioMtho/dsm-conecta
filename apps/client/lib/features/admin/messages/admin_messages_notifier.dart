import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../content/admin_content_models.dart';
import '../content/admin_content_repository.dart';

enum ContactMessageFilter {
  pending('Pendentes', false),
  resolved('Resolvidas', true),
  all('Todas', null);

  final String label;
  final bool? isResolvedParam;

  const ContactMessageFilter(this.label, this.isResolvedParam);
}

class AdminMessagesState {
  static const Object _sentinel = Object();

  final ContactMessageFilter filter;
  final List<AdminContactMessage> items;
  final int total;
  final int limit;
  final int offset;
  final bool isLoading;
  final Set<String> updatingIds;
  final String? errorMessage;
  final String? feedbackMessage;

  const AdminMessagesState({
    this.filter = ContactMessageFilter.pending,
    this.items = const [],
    this.total = 0,
    this.limit = 20,
    this.offset = 0,
    this.isLoading = false,
    this.updatingIds = const {},
    this.errorMessage,
    this.feedbackMessage,
  });

  AdminMessagesState copyWith({
    ContactMessageFilter? filter,
    List<AdminContactMessage>? items,
    int? total,
    int? limit,
    int? offset,
    bool? isLoading,
    Set<String>? updatingIds,
    Object? errorMessage = _sentinel,
    Object? feedbackMessage = _sentinel,
  }) {
    return AdminMessagesState(
      filter: filter ?? this.filter,
      items: items ?? this.items,
      total: total ?? this.total,
      limit: limit ?? this.limit,
      offset: offset ?? this.offset,
      isLoading: isLoading ?? this.isLoading,
      updatingIds: updatingIds ?? this.updatingIds,
      errorMessage: errorMessage == _sentinel
          ? this.errorMessage
          : errorMessage as String?,
      feedbackMessage: feedbackMessage == _sentinel
          ? this.feedbackMessage
          : feedbackMessage as String?,
    );
  }

  bool get hasPrevious => offset > 0;
  bool get hasNext => offset + items.length < total;
}

class AdminMessagesNotifier extends StateNotifier<AdminMessagesState> {
  final AdminContentRepository _repository;

  AdminMessagesNotifier({required this._repository})
      : super(const AdminMessagesState()) {
    load();
  }

  Future<void> load() async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final page = await _repository.listContactMessages(
        isResolved: state.filter.isResolvedParam,
        limit: state.limit,
        offset: state.offset,
      );
      state = state.copyWith(
        items: page.items,
        total: page.total,
        limit: page.limit,
        offset: page.offset,
        isLoading: false,
      );
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Erro ao carregar dúvidas: ${e.toString()}',
      );
    }
  }

  Future<void> selectFilter(ContactMessageFilter filter) async {
    if (state.filter == filter) return;
    state = state.copyWith(filter: filter, offset: 0, feedbackMessage: null);
    await load();
  }

  Future<void> nextPage() async {
    if (!state.hasNext) return;
    state = state.copyWith(offset: state.offset + state.limit);
    await load();
  }

  Future<void> previousPage() async {
    if (!state.hasPrevious) return;
    state = state.copyWith(offset: (state.offset - state.limit).clamp(0, 999999));
    await load();
  }

  Future<void> toggleResolve(AdminContactMessage message) async {
    final newIsResolved = !message.isResolved;
    final updatedUpdating = Set<String>.from(state.updatingIds)..add(message.id);
    state = state.copyWith(updatingIds: updatedUpdating, feedbackMessage: null);

    try {
      await _repository.resolveContactMessage(message.id, isResolved: newIsResolved);
      final feedback = newIsResolved
          ? 'Dúvida marcada como resolvida.'
          : 'Dúvida reaberta.';
      
      final updatedUpdatingFinal = Set<String>.from(state.updatingIds)..remove(message.id);
      state = state.copyWith(updatingIds: updatedUpdatingFinal, feedbackMessage: feedback);
      await load();
    } catch (e) {
      final updatedUpdatingFinal = Set<String>.from(state.updatingIds)..remove(message.id);
      state = state.copyWith(
        updatingIds: updatedUpdatingFinal,
        errorMessage: 'Erro ao atualizar dúvida: ${e.toString()}',
      );
    }
  }
}

final adminMessagesNotifierProvider =
    StateNotifierProvider.autoDispose<AdminMessagesNotifier, AdminMessagesState>((ref) {
  return AdminMessagesNotifier(
    repository: ref.watch(adminContentRepositoryProvider),
  );
});
