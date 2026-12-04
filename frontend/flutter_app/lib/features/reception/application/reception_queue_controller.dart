import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/app_exception.dart';
import '../../../core/network/pagination_meta.dart';
import '../../applicant/data/models/application_enums.dart';
import '../../applicant/data/models/application_models.dart';
import '../data/models/reception_models.dart';
import '../data/reception_repository.dart';

@immutable
class ReceptionQueueState {
  const ReceptionQueueState({
    this.items = const [],
    this.pagination,
    this.isLoading = false,
    this.isLoadingMore = false,
    this.error,
    this.search = '',
    this.workflowStatus,
    this.severityLevel,
    this.crisisType,
    this.submissionSource,
    this.sortBy = 'latest',
    this.location,
  });

  final List<Application> items;
  final PaginationMeta? pagination;
  final bool isLoading;
  final bool isLoadingMore;
  final AppException? error;

  final String search;
  final WorkflowStatus? workflowStatus;
  final String? severityLevel;
  final CrisisType? crisisType;
  final SubmissionSource? submissionSource;
  final String sortBy;
  final String? location;

  bool get hasMore => pagination?.hasNext ?? false;

  bool get hasActiveFilter =>
      search.trim().isNotEmpty ||
      workflowStatus != null ||
      severityLevel != null ||
      crisisType != null ||
      submissionSource != null ||
      sortBy != 'latest' ||
      (location != null && location!.trim().isNotEmpty);

  ReceptionQueueState copyWith({
    List<Application>? items,
    PaginationMeta? pagination,
    bool? isLoading,
    bool? isLoadingMore,
    AppException? error,
    bool clearError = false,
    String? search,
    WorkflowStatus? workflowStatus,
    bool clearWorkflowStatus = false,
    String? severityLevel,
    bool clearSeverityLevel = false,
    CrisisType? crisisType,
    bool clearCrisisType = false,
    SubmissionSource? submissionSource,
    bool clearSubmissionSource = false,
    String? sortBy,
    String? location,
    bool clearLocation = false,
  }) {
    return ReceptionQueueState(
      items: items ?? this.items,
      pagination: pagination ?? this.pagination,
      isLoading: isLoading ?? this.isLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      error: clearError ? null : (error ?? this.error),
      search: search ?? this.search,
      workflowStatus: clearWorkflowStatus
          ? null
          : (workflowStatus ?? this.workflowStatus),
      severityLevel: clearSeverityLevel
          ? null
          : (severityLevel ?? this.severityLevel),
      crisisType:
          clearCrisisType ? null : (crisisType ?? this.crisisType),
      submissionSource: clearSubmissionSource
          ? null
          : (submissionSource ?? this.submissionSource),
      sortBy: sortBy ?? this.sortBy,
      location: clearLocation ? null : (location ?? this.location),
    );
  }
}

class ReceptionQueueController extends StateNotifier<ReceptionQueueState> {
  ReceptionQueueController(this._repo) : super(const ReceptionQueueState()) {
    refresh();
  }

  final ReceptionRepository _repo;

  Future<void> refresh({bool showLoading = true}) async {
    if (showLoading) {
      state = state.copyWith(isLoading: true, clearError: true);
    }
    try {
      final page = await _repo.listQueue(
        filter: ReceptionQueueFilter(
          submissionSource: state.submissionSource?.toApi(),
          workflowStatus: state.workflowStatus?.toApi(),
          severityLevel: state.severityLevel,
          crisisType: state.crisisType?.toApi(),
          location: state.location,
          search: state.search.trim().isNotEmpty ? state.search.trim() : null,
          sortBy: state.sortBy,
          page: 1,
          limit: 20,
        ),
      );
      state = state.copyWith(
        items: page.items,
        pagination: page.pagination,
        isLoading: false,
        clearError: true,
      );
    } on AppException catch (e) {
      state = state.copyWith(isLoading: false, error: e);
    } catch (e) {
      state = state.copyWith(isLoading: false, error: AppException.from(e));
    }
  }

  Future<void> loadMore() async {
    if (state.isLoading || state.isLoadingMore || !state.hasMore) return;
    final nextPage = (state.pagination?.page ?? 1) + 1;
    state = state.copyWith(isLoadingMore: true);

    try {
      final page = await _repo.listQueue(
        filter: ReceptionQueueFilter(
          submissionSource: state.submissionSource?.toApi(),
          workflowStatus: state.workflowStatus?.toApi(),
          severityLevel: state.severityLevel,
          crisisType: state.crisisType?.toApi(),
          location: state.location,
          search: state.search.trim().isNotEmpty ? state.search.trim() : null,
          sortBy: state.sortBy,
          page: nextPage,
          limit: 20,
        ),
      );
      state = state.copyWith(
        items: [...state.items, ...page.items],
        pagination: page.pagination,
        isLoadingMore: false,
      );
    } catch (_) {
      state = state.copyWith(isLoadingMore: false);
    }
  }

  void setSearch(String search) {
    if (state.search == search) return;
    state = state.copyWith(search: search);
    refresh();
  }

  void setWorkflowStatus(WorkflowStatus? status) {
    if (state.workflowStatus == status) return;
    state = state.copyWith(
      workflowStatus: status,
      clearWorkflowStatus: status == null,
    );
    refresh();
  }

  void setSeverityLevel(String? severity) {
    if (state.severityLevel == severity) return;
    state = state.copyWith(
      severityLevel: severity,
      clearSeverityLevel: severity == null,
    );
    refresh();
  }

  void setCrisisType(CrisisType? crisis) {
    if (state.crisisType == crisis) return;
    state = state.copyWith(
      crisisType: crisis,
      clearCrisisType: crisis == null,
    );
    refresh();
  }

  void setSubmissionSource(SubmissionSource? source) {
    if (state.submissionSource == source) return;
    state = state.copyWith(
      submissionSource: source,
      clearSubmissionSource: source == null,
    );
    refresh();
  }

  void setSortBy(String sortBy) {
    if (state.sortBy == sortBy) return;
    state = state.copyWith(sortBy: sortBy);
    refresh();
  }

  void clearFilters() {
    state = state.copyWith(
      search: '',
      clearWorkflowStatus: true,
      clearSeverityLevel: true,
      clearCrisisType: true,
      clearSubmissionSource: true,
      sortBy: 'latest',
      clearLocation: true,
    );
    refresh();
  }
}

final receptionQueueControllerProvider =
    StateNotifierProvider.autoDispose<ReceptionQueueController, ReceptionQueueState>((ref) {
  final repo = ref.watch(receptionRepositoryProvider);
  return ReceptionQueueController(repo);
});
