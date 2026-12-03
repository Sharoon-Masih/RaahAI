import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/app_exception.dart';
import '../../../core/network/pagination_meta.dart';
import '../../auth/data/models/user_model.dart';
import '../data/admin_models.dart';
import '../data/admin_repository.dart';

/// State representation for the Admin Users screen.
@immutable
class AdminUsersState {
  const AdminUsersState({
    this.isLoading = false,
    this.filter = const AdminUsersFilter(),
    this.users = const [],
    this.pagination,
    this.errorMessage,
    this.statusTogglingUserId,
  });

  final bool isLoading;
  final AdminUsersFilter filter;
  final List<User> users;
  final PaginationMeta? pagination;
  final String? errorMessage;
  final String? statusTogglingUserId;

  /// Returns the users filtered by client-side search query and status filter.
  List<User> get filteredUsers {
    final query = filter.searchQuery.trim().toLowerCase();
    final status = filter.status;

    return users.where((u) {
      if (status == AdminStatusFilter.activeOnly && !u.isActive) {
        return false;
      }
      if (status == AdminStatusFilter.inactiveOnly && u.isActive) {
        return false;
      }

      if (query.isNotEmpty) {
        final matchName = u.fullName.toLowerCase().contains(query);
        final matchEmail = (u.email ?? '').toLowerCase().contains(query);
        final matchPhone = (u.phone ?? '').contains(query);
        final matchCity = (u.city ?? '').toLowerCase().contains(query);
        if (!matchName && !matchEmail && !matchPhone && !matchCity) {
          return false;
        }
      }

      return true;
    }).toList();
  }

  AdminUsersState copyWith({
    bool? isLoading,
    AdminUsersFilter? filter,
    List<User>? users,
    PaginationMeta? pagination,
    String? errorMessage,
    bool clearError = false,
    String? statusTogglingUserId,
    bool clearStatusToggling = false,
  }) {
    return AdminUsersState(
      isLoading: isLoading ?? this.isLoading,
      filter: filter ?? this.filter,
      users: users ?? this.users,
      pagination: pagination ?? this.pagination,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      statusTogglingUserId: clearStatusToggling
          ? null
          : (statusTogglingUserId ?? this.statusTogglingUserId),
    );
  }
}

/// Controller managing user listing, filtering, search, pagination, and status toggling.
class AdminUsersController extends StateNotifier<AdminUsersState> {
  AdminUsersController(this._repository) : super(const AdminUsersState()) {
    loadUsers();
  }

  final AdminRepository _repository;

  /// Load user records matching the current filter.
  Future<void> loadUsers() async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final page = await _repository.listUsers(filter: state.filter);
      state = state.copyWith(
        isLoading: false,
        users: page.data,
        pagination: page.pagination,
      );
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: AppException.from(e).message,
      );
    }
  }

  /// Change role filter tab and reload from server.
  void setRoleFilter(AdminRoleFilter role) {
    if (state.filter.role == role) return;
    state = state.copyWith(
      filter: state.filter.copyWith(role: role, page: 1),
    );
    loadUsers();
  }

  /// Change active status filter.
  void setStatusFilter(AdminStatusFilter status) {
    state = state.copyWith(
      filter: state.filter.copyWith(status: status),
    );
  }

  /// Update client-side search query.
  void setSearchQuery(String query) {
    state = state.copyWith(
      filter: state.filter.copyWith(searchQuery: query),
    );
  }

  /// Navigate between pagination pages.
  void setPage(int page) {
    if (state.filter.page == page) return;
    state = state.copyWith(
      filter: state.filter.copyWith(page: page),
    );
    loadUsers();
  }

  /// Toggle account active status (with confirmation handled in UI).
  Future<bool> toggleUserStatus(String userId, bool newActiveState) async {
    state = state.copyWith(
      statusTogglingUserId: userId,
      clearError: true,
    );
    try {
      final updated = await _repository.updateUserStatus(
        userId: userId,
        isActive: newActiveState,
      );
      final updatedList = state.users.map((u) {
        return u.id == userId ? updated : u;
      }).toList();

      state = state.copyWith(
        users: updatedList,
        clearStatusToggling: true,
      );
      return true;
    } catch (e) {
      state = state.copyWith(
        errorMessage: AppException.from(e).message,
        clearStatusToggling: true,
      );
      return false;
    }
  }
}

/// State notifier provider for [AdminUsersController].
final adminUsersControllerProvider =
    StateNotifierProvider.autoDispose<AdminUsersController, AdminUsersState>((ref) {
  return AdminUsersController(ref.watch(adminRepositoryProvider));
});
