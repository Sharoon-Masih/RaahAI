import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/app_exception.dart';
import '../../../core/network/pagination_meta.dart';
import '../../auth/application/logout_controller.dart';
import '../../auth/application/session_controller.dart';
import '../../notifications/application/push_message_handler.dart';
import '../data/applicant_repository.dart';
import '../data/models/application_enums.dart';
import '../data/models/application_models.dart';

/// Filter chip groups for the Applicant "My applications" list (T4.4).
enum ApplicantStatusGroup {
  all,
  inReview,
  needsUpdate,
  approvedAndActive,
  completed,
  rejected;

  String get label {
    switch (this) {
      case ApplicantStatusGroup.all:
        return 'All';
      case ApplicantStatusGroup.inReview:
        return 'In review';
      case ApplicantStatusGroup.needsUpdate:
        return 'Needs update';
      case ApplicantStatusGroup.approvedAndActive:
        return 'Approved and active';
      case ApplicantStatusGroup.completed:
        return 'Completed';
      case ApplicantStatusGroup.rejected:
        return 'Rejected';
    }
  }

  /// Maps UI filter group to backend `workflow_status` query param.
  WorkflowStatus? toWorkflowStatus() {
    switch (this) {
      case ApplicantStatusGroup.all:
        return null;
      case ApplicantStatusGroup.inReview:
        return WorkflowStatus.pendingReview;
      case ApplicantStatusGroup.needsUpdate:
        return WorkflowStatus.objectionRaised;
      case ApplicantStatusGroup.approvedAndActive:
        return WorkflowStatus.approved;
      case ApplicantStatusGroup.completed:
        return WorkflowStatus.completed;
      case ApplicantStatusGroup.rejected:
        return WorkflowStatus.rejected;
    }
  }
}

@immutable
class MyApplicationsState {
  const MyApplicationsState({
    this.items = const [],
    this.pagination,
    this.statusGroup = ApplicantStatusGroup.all,
    this.crisisType,
    this.isLoading = false,
    this.isLoadingMore = false,
    this.error,
  });

  final List<Application> items;
  final PaginationMeta? pagination;
  final ApplicantStatusGroup statusGroup;
  final CrisisType? crisisType;
  final bool isLoading;
  final bool isLoadingMore;
  final AppException? error;

  bool get hasMore => pagination?.hasNext ?? false;
  bool get hasActiveFilter =>
      statusGroup != ApplicantStatusGroup.all || crisisType != null;

  MyApplicationsState copyWith({
    List<Application>? items,
    PaginationMeta? pagination,
    ApplicantStatusGroup? statusGroup,
    CrisisType? crisisType,
    bool clearCrisisType = false,
    bool? isLoading,
    bool? isLoadingMore,
    AppException? error,
    bool clearError = false,
  }) {
    return MyApplicationsState(
      items: items ?? this.items,
      pagination: pagination ?? this.pagination,
      statusGroup: statusGroup ?? this.statusGroup,
      crisisType: clearCrisisType ? null : (crisisType ?? this.crisisType),
      isLoading: isLoading ?? this.isLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

/// Manages paginated applicant cases list with status & crisis filters.
class MyApplicationsController extends StateNotifier<MyApplicationsState> {
  MyApplicationsController(this._ref, this._repository)
      : super(const MyApplicationsState());

  final Ref _ref;
  final ApplicantRepository _repository;

  Future<void> refresh({bool showLoading = true}) async {
    if (!_ref.read(sessionControllerProvider).isSignedIn) return;
    if (showLoading) {
      state = state.copyWith(isLoading: true, clearError: true);
    } else {
      state = state.copyWith(clearError: true);
    }

    try {
      final page = await _repository.listMyApplications(
        workflowStatus: state.statusGroup.toWorkflowStatus(),
        crisisType: state.crisisType,
        page: 1,
        limit: 20,
      );
      if (!mounted) return;
      state = state.copyWith(
        items: page.items,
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

  Future<void> loadMore() async {
    if (!state.hasMore || state.isLoadingMore || state.isLoading) return;
    final nextPage = (state.pagination?.page ?? 1) + 1;
    state = state.copyWith(isLoadingMore: true);

    try {
      final page = await _repository.listMyApplications(
        workflowStatus: state.statusGroup.toWorkflowStatus(),
        crisisType: state.crisisType,
        page: nextPage,
        limit: 20,
      );
      if (!mounted) return;
      state = state.copyWith(
        items: [...state.items, ...page.items],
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

  Future<void> setStatusGroup(ApplicantStatusGroup group) async {
    if (state.statusGroup == group) return;
    state = state.copyWith(statusGroup: group);
    await refresh(showLoading: true);
  }

  Future<void> setCrisisType(CrisisType? type) async {
    if (state.crisisType == type) return;
    state = state.copyWith(
      crisisType: type,
      clearCrisisType: type == null,
    );
    await refresh(showLoading: true);
  }

  Future<void> clearFilters() async {
    state = state.copyWith(
      statusGroup: ApplicantStatusGroup.all,
      clearCrisisType: true,
    );
    await refresh(showLoading: true);
  }
}

final myApplicationsControllerProvider =
    StateNotifierProvider<MyApplicationsController, MyApplicationsState>((ref) {
  ref.watch(sessionEpochProvider);
  final repo = ref.watch(applicantRepositoryProvider);
  final controller = MyApplicationsController(ref, repo);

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
