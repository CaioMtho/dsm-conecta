import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api/api_exceptions.dart';
import '../content/admin_content_models.dart';
import '../content/admin_content_repository.dart';

class AdminUsersState {
  final List<AdminManagedUser> items;
  final int total;
  final int limit;
  final int offset;
  final bool isLoading;
  final bool isSubmitting;
  final String? errorMessage;
  final String? feedbackMessage;

  const AdminUsersState({
    this.items = const <AdminManagedUser>[],
    this.total = 0,
    this.limit = 20,
    this.offset = 0,
    this.isLoading = false,
    this.isSubmitting = false,
    this.errorMessage,
    this.feedbackMessage,
  });

  static const Object _sentinel = Object();

  AdminUsersState copyWith({
    List<AdminManagedUser>? items,
    int? total,
    int? limit,
    int? offset,
    bool? isLoading,
    bool? isSubmitting,
    Object? errorMessage = _sentinel,
    Object? feedbackMessage = _sentinel,
  }) {
    return AdminUsersState(
      items: items ?? this.items,
      total: total ?? this.total,
      limit: limit ?? this.limit,
      offset: offset ?? this.offset,
      isLoading: isLoading ?? this.isLoading,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      errorMessage: errorMessage == _sentinel
          ? this.errorMessage
          : errorMessage as String?,
      feedbackMessage: feedbackMessage == _sentinel
          ? this.feedbackMessage
          : feedbackMessage as String?,
    );
  }
}

class AdminUsersNotifier extends StateNotifier<AdminUsersState> {
  final AdminContentRepository _repository;

  AdminUsersNotifier({required this._repository})
      : super(const AdminUsersState());

  Future<void> load({int offset = 0}) async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final page = await _repository.listUsers(
        limit: state.limit,
        offset: offset,
      );
      state = state.copyWith(
        items: page.items,
        total: page.total,
        limit: page.limit,
        offset: page.offset,
        isLoading: false,
      );
    } on ApiException catch (error) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: error.message.isNotEmpty
            ? error.message
            : 'Erro ao carregar usuários.',
      );
    } catch (_) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Erro inesperado ao carregar usuários.',
      );
    }
  }

  Future<void> nextPage() async {
    if (state.offset + state.limit < state.total && !state.isLoading) {
      await load(offset: state.offset + state.limit);
    }
  }

  Future<void> previousPage() async {
    if (state.offset > 0 && !state.isLoading) {
      final newOffset = state.offset - state.limit;
      await load(offset: newOffset < 0 ? 0 : newOffset);
    }
  }

  Future<bool> createUser(AdminUserCreateRequest request) async {
    state = state.copyWith(isSubmitting: true, errorMessage: null, feedbackMessage: null);
    try {
      await _repository.createUser(request);
      state = state.copyWith(
        isSubmitting: false,
        feedbackMessage: 'Usuário criado com sucesso!',
      );
      await load(offset: state.offset);
      return true;
    } on ApiException catch (error) {
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: error.message.isNotEmpty
            ? error.message
            : 'Erro ao criar usuário.',
      );
      return false;
    } catch (_) {
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: 'Erro inesperado ao criar usuário.',
      );
      return false;
    }
  }

  Future<bool> updateUser(String id, AdminUserUpdateRequest request) async {
    state = state.copyWith(isSubmitting: true, errorMessage: null, feedbackMessage: null);
    try {
      await _repository.updateUser(id, request);
      state = state.copyWith(
        isSubmitting: false,
        feedbackMessage: 'Usuário atualizado com sucesso!',
      );
      await load(offset: state.offset);
      return true;
    } on ApiException catch (error) {
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: error.message.isNotEmpty
            ? error.message
            : 'Erro ao atualizar usuário.',
      );
      return false;
    } catch (_) {
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: 'Erro inesperado ao atualizar usuário.',
      );
      return false;
    }
  }

  void clearMessages() {
    if (state.errorMessage != null || state.feedbackMessage != null) {
      state = state.copyWith(errorMessage: null, feedbackMessage: null);
    }
  }
}

final adminUsersNotifierProvider =
    StateNotifierProvider.autoDispose<AdminUsersNotifier, AdminUsersState>((ref) {
  return AdminUsersNotifier(
    repository: ref.watch(adminContentRepositoryProvider),
  );
});
