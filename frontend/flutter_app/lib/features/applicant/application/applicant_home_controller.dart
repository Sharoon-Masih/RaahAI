import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/app_exception.dart';
import '../../auth/application/logout_controller.dart';
import '../../auth/application/session_controller.dart';
import '../../notifications/application/push_message_handler.dart';
import '../data/applicant_repository.dart';
import '../data/models/application_enums.dart';
import '../data/models/application_models.dart';

/// State for Applicant Home dashboard.
@immutable
class ApplicantHomeState {
  const ApplicantHomeState({
    this.cases = const [],
    this.isLoading = false,
    this.error,
  });

  final List<Application> cases;
  final bool isLoading;
  final AppException? error;

  int get activeCount => cases
      .where(
        (c) =>
            c.workflowStatus != WorkflowStatus.completed &&
            c.workflowStatus != WorkflowStatus.rejected &&
            c.workflowStatus != WorkflowStatus.objectionRaised,
      )
      .length;

  int get needsUpdateCount => cases
      .where((c) => c.workflowStatus == WorkflowStatus.objectionRaised)
      .length;

  int get completedCount =>
      cases.where((c) => c.workflowStatus == WorkflowStatus.completed).length;

  Application? get latestActiveCase {
    for (final c in cases) {
      if (c.workflowStatus != WorkflowStatus.completed &&
          c.workflowStatus != WorkflowStatus.rejected) {
        return c;
      }
    }
    return cases.isNotEmpty ? cases.first : null;
  }

  List<Application> get recentCases => cases.take(3).toList();

  ApplicantHomeState copyWith({
    List<Application>? cases,
    bool? isLoading,
    AppException? error,
    bool clearError = false,
  }) {
    return ApplicantHomeState(
      cases: cases ?? this.cases,
      isLoading: isLoading ?? this.isLoading,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

/// Manages Applicant Home data loading and pull-to-refresh.
class ApplicantHomeController extends StateNotifier<ApplicantHomeState> {
  ApplicantHomeController(this._ref, this._repository)
      : super(const ApplicantHomeState());

  final Ref _ref;
  final ApplicantRepository _repository;

  Future<void> load({bool showLoading = true}) async {
    if (!_ref.read(sessionControllerProvider).isSignedIn) return;
    if (showLoading) {
      state = state.copyWith(isLoading: true, clearError: true);
    } else {
      state = state.copyWith(clearError: true);
    }

    try {
      final page = await _repository.listMyApplications(page: 1, limit: 50);
      if (!mounted) return;
      state = state.copyWith(
        cases: page.items,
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
}

/// Provider for [ApplicantHomeController]. Resets on logout and refreshes on push.
final applicantHomeControllerProvider =
    StateNotifierProvider<ApplicantHomeController, ApplicantHomeState>((ref) {
  ref.watch(sessionEpochProvider);
  final repo = ref.watch(applicantRepositoryProvider);
  final controller = ApplicantHomeController(ref, repo);

  ref.listen<int>(
    pushReceivedTickProvider,
    (prev, next) {
      if (prev != null && next != prev) {
        controller.load(showLoading: false);
      }
    },
  );

  return controller;
});
