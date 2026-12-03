import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/app_exception.dart';
import '../../../core/network/pagination_meta.dart';
import '../../auth/application/logout_controller.dart';
import '../../auth/application/session_controller.dart';
import '../../notifications/application/push_message_handler.dart';
import '../data/models/volunteer_task_models.dart';
import '../data/volunteer_tasks_repository.dart';

/// Status tabs for the Volunteer Task List screen (T6.3).
enum VolunteerTaskTab {
  assigned,
  inProgress,
  submitted,
  all;

  String get label {
    switch (this) {
      case VolunteerTaskTab.assigned:
        return 'Assigned';
      case VolunteerTaskTab.inProgress:
        return 'In progress';
      case VolunteerTaskTab.submitted:
        return 'Submitted';
      case VolunteerTaskTab.all:
        return 'All';
    }
  }

  /// Maps tab selection to backend `status` query param on `GET /volunteer/tasks`.
  VolunteerTaskStatus? toStatus() {
    switch (this) {
      case VolunteerTaskTab.assigned:
        return VolunteerTaskStatus.assigned;
      case VolunteerTaskTab.inProgress:
        return VolunteerTaskStatus.inProgress;
      case VolunteerTaskTab.submitted:
        return VolunteerTaskStatus.deliverySubmitted;
      case VolunteerTaskTab.all:
        return null;
    }
  }

  static VolunteerTaskTab fromQueryParam(String? raw) {
    switch (raw?.toUpperCase().trim()) {
      case 'ASSIGNED':
        return VolunteerTaskTab.assigned;
      case 'IN_PROGRESS':
        return VolunteerTaskTab.inProgress;
      case 'DELIVERY_SUBMITTED':
      case 'SUBMITTED':
        return VolunteerTaskTab.submitted;
      case 'ALL':
        return VolunteerTaskTab.all;
      default:
        return VolunteerTaskTab.assigned;
    }
  }
}

/// Immutable state for paginated volunteer task list.
@immutable
class VolunteerTasksState {
  const VolunteerTasksState({
    this.items = const [],
    this.pagination,
    this.activeTab = VolunteerTaskTab.assigned,
    this.isLoading = false,
    this.isLoadingMore = false,
    this.error,
  });

  final List<VolunteerTask> items;
  final PaginationMeta? pagination;
  final VolunteerTaskTab activeTab;
  final bool isLoading;
  final bool isLoadingMore;
  final AppException? error;

  bool get hasMore => pagination?.hasNext ?? false;

  VolunteerTasksState copyWith({
    List<VolunteerTask>? items,
    PaginationMeta? pagination,
    bool clearPagination = false,
    VolunteerTaskTab? activeTab,
    bool? isLoading,
    bool? isLoadingMore,
    AppException? error,
    bool clearError = false,
  }) {
    return VolunteerTasksState(
      items: items ?? this.items,
      pagination:
          clearPagination ? null : (pagination ?? this.pagination),
      activeTab: activeTab ?? this.activeTab,
      isLoading: isLoading ?? this.isLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

/// Manages fetching, tab filtering, pull-to-refresh, and pagination for volunteer tasks.
class VolunteerTasksController extends StateNotifier<VolunteerTasksState> {
  VolunteerTasksController(this._ref, this._repository)
      : super(const VolunteerTasksState());

  final Ref _ref;
  final VolunteerTasksRepository _repository;

  /// Fetches page 1 for the current [VolunteerTasksState.activeTab].
  Future<void> refresh({bool showLoading = true}) async {
    if (!_ref.read(sessionControllerProvider).isSignedIn) return;

    if (showLoading) {
      state = state.copyWith(isLoading: true, clearError: true);
    } else {
      state = state.copyWith(clearError: true);
    }

    try {
      final page = await _repository.listMyTasks(
        filter: VolunteerTaskListFilter(
          status: state.activeTab.toStatus(),
          page: 1,
          limit: 20,
        ),
      );
      if (!mounted) return;
      state = state.copyWith(
        items: page.data,
        pagination: page.pagination,
        isLoading: false,
        clearError: true,
      );
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(
        isLoading: false,
        error: AppException.from(e),
      );
    }
  }

  /// Appends the next page of tasks when scrolling near the end of the list.
  Future<void> loadMore() async {
    if (!state.hasMore || state.isLoadingMore || state.isLoading) return;
    if (!_ref.read(sessionControllerProvider).isSignedIn) return;

    final nextPage = (state.pagination?.page ?? 1) + 1;
    state = state.copyWith(isLoadingMore: true, clearError: true);

    try {
      final page = await _repository.listMyTasks(
        filter: VolunteerTaskListFilter(
          status: state.activeTab.toStatus(),
          page: nextPage,
          limit: 20,
        ),
      );
      if (!mounted) return;
      state = state.copyWith(
        items: [...state.items, ...page.data],
        pagination: page.pagination,
        isLoadingMore: false,
      );
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(
        isLoadingMore: false,
        error: AppException.from(e),
      );
    }
  }

  /// Switches the active status tab and reloads page 1 from the backend.
  Future<void> setTab(VolunteerTaskTab tab) async {
    if (state.activeTab == tab && state.items.isNotEmpty) return;
    state = state.copyWith(
      activeTab: tab,
      items: const [],
      clearPagination: true,
    );
    await refresh(showLoading: true);
  }
}

/// Provider for [VolunteerTasksController]. Resets on logout and refreshes on push.
final volunteerTasksControllerProvider =
    StateNotifierProvider<VolunteerTasksController, VolunteerTasksState>((ref) {
  ref.watch(sessionEpochProvider);
  final repo = ref.watch(volunteerTasksRepositoryProvider);
  final controller = VolunteerTasksController(ref, repo);

  ref.listen<int>(
    pushReceivedTickProvider,
    (prev, next) {
      if (prev != null && next != prev) {
        controller.refresh(showLoading: false);
      }
    },
  );

  return controller;
});
