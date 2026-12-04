import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/app_exception.dart';
import '../../auth/application/logout_controller.dart';
import '../../notifications/application/push_message_handler.dart';
import '../data/applicant_repository.dart';
import '../data/models/application_enums.dart';
import '../data/models/application_models.dart';

@immutable
class ApplicantCaseDetailState {
  const ApplicantCaseDetailState({
    this.detail,
    this.isLoading = false,
    this.error,
  });

  final ApplicationDetail? detail;
  final bool isLoading;
  final AppException? error;

  ApplicantCaseDetailState copyWith({
    ApplicationDetail? detail,
    bool? isLoading,
    AppException? error,
    bool clearError = false,
  }) {
    return ApplicantCaseDetailState(
      detail: detail ?? this.detail,
      isLoading: isLoading ?? this.isLoading,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

/// Manages single application detail + 6-second polling while `SUBMITTED` or `AI_PROCESSING`.
class ApplicantCaseDetailController
    extends StateNotifier<ApplicantCaseDetailState> {
  ApplicantCaseDetailController(
    this._repository,
    this.applicationId, {
    Duration pollInterval = const Duration(seconds: 6),
  })  : _pollInterval = pollInterval,
        super(const ApplicantCaseDetailState());

  final ApplicantRepository _repository;
  final String applicationId;
  final Duration _pollInterval;

  Timer? _pollTimer;

  bool get isPolling => _pollTimer?.isActive ?? false;

  static bool _shouldPoll(WorkflowStatus status) =>
      status == WorkflowStatus.submitted ||
      status == WorkflowStatus.aiProcessing;

  Future<void> load({bool showLoading = true}) async {
    if (showLoading) {
      state = state.copyWith(isLoading: true, clearError: true);
    } else {
      state = state.copyWith(clearError: true);
    }

    try {
      final detail = await _repository.getApplicationDetail(applicationId);
      if (!mounted) return;
      state = state.copyWith(
        detail: detail,
        isLoading: false,
        clearError: true,
      );
      _syncPolling(detail.workflowStatus);
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(
        isLoading: false,
        error: AppException.from(e),
      );
    }
  }

  void _syncPolling(WorkflowStatus status) {
    if (_shouldPoll(status)) {
      _pollTimer ??= Timer.periodic(_pollInterval, (_) {
        load(showLoading: false);
      });
    } else {
      _stopPolling();
    }
  }

  void _stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  @override
  void dispose() {
    _stopPolling();
    super.dispose();
  }
}

final applicantCaseDetailControllerProvider = StateNotifierProvider.autoDispose
    .family<ApplicantCaseDetailController, ApplicantCaseDetailState, String>(
  (ref, applicationId) {
    ref.watch(sessionEpochProvider);
    final repo = ref.watch(applicantRepositoryProvider);
    final controller = ApplicantCaseDetailController(repo, applicationId);

    ref.listen<int>(
      pushReceivedTickProvider,
      (prev, next) {
        if (prev != null && next != prev) {
          controller.load(showLoading: false);
        }
      },
    );

    return controller;
  },
);
