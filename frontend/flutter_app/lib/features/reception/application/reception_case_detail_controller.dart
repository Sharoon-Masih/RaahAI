import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/app_exception.dart';
import '../../applicant/data/models/application_enums.dart';
import '../data/models/reception_models.dart';
import '../data/reception_repository.dart';

@immutable
class ReceptionCaseDetailState {
  const ReceptionCaseDetailState({
    this.detail,
    this.isLoading = false,
    this.isActionLoading = false,
    this.error,
    this.actionSuccessMessage,
  });

  final ReceptionCaseDetail? detail;
  final bool isLoading;
  final bool isActionLoading;
  final AppException? error;
  final String? actionSuccessMessage;

  ReceptionCaseDetailState copyWith({
    ReceptionCaseDetail? detail,
    bool? isLoading,
    bool? isActionLoading,
    AppException? error,
    bool clearError = false,
    String? actionSuccessMessage,
    bool clearActionMessage = false,
  }) {
    return ReceptionCaseDetailState(
      detail: detail ?? this.detail,
      isLoading: isLoading ?? this.isLoading,
      isActionLoading: isActionLoading ?? this.isActionLoading,
      error: clearError ? null : (error ?? this.error),
      actionSuccessMessage: clearActionMessage
          ? null
          : (actionSuccessMessage ?? this.actionSuccessMessage),
    );
  }
}

/// Controller managing a single reception case detail view, polling during AI processing,
/// and executing triage & dispatch actions.
class ReceptionCaseDetailController
    extends StateNotifier<ReceptionCaseDetailState> {
  ReceptionCaseDetailController(
    this._repository,
    this.applicationId, {
    Duration pollInterval = const Duration(seconds: 5),
  })  : _pollInterval = pollInterval,
        super(const ReceptionCaseDetailState());

  final ReceptionRepository _repository;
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
      final detail = await _repository.getDetail(applicationId);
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

  Future<bool> approve({
    String? notes,
    String? volunteerId,
    String? instruction,
    String? smsText,
  }) async {
    state = state.copyWith(isActionLoading: true, clearError: true);
    try {
      final updated = await _repository.approve(
        applicationId,
        input: ApproveApplicationInput(
          adminNotes: notes,
          volunteerId: volunteerId,
          volunteerInstruction: instruction,
          smsText: smsText,
        ),
      );
      if (!mounted) return false;
      state = state.copyWith(
        detail: updated,
        isActionLoading: false,
        actionSuccessMessage: 'Case approved successfully',
      );
      return true;
    } catch (e) {
      if (!mounted) return false;
      state = state.copyWith(
        isActionLoading: false,
        error: AppException.from(e),
      );
      return false;
    }
  }

  Future<bool> assignVolunteer({
    required String volunteerId,
    String? instruction,
    String? smsText,
  }) async {
    state = state.copyWith(isActionLoading: true, clearError: true);
    try {
      final updated = await _repository.assignVolunteer(
        applicationId,
        AssignVolunteerInput(
          volunteerId: volunteerId,
          volunteerInstruction: instruction,
          smsText: smsText,
        ),
      );
      if (!mounted) return false;
      state = state.copyWith(
        detail: updated,
        isActionLoading: false,
        actionSuccessMessage: 'Volunteer assigned successfully',
      );
      return true;
    } catch (e) {
      if (!mounted) return false;
      state = state.copyWith(
        isActionLoading: false,
        error: AppException.from(e),
      );
      return false;
    }
  }

  Future<bool> raiseObjection({
    required List<String> reasons,
    String? adminNotes,
  }) async {
    state = state.copyWith(isActionLoading: true, clearError: true);
    try {
      final updated = await _repository.raiseObjection(
        applicationId,
        RaiseObjectionInput(
          reasons: reasons,
          adminNotes: adminNotes,
        ),
      );
      if (!mounted) return false;
      state = state.copyWith(
        detail: updated,
        isActionLoading: false,
        actionSuccessMessage: 'Objection raised successfully',
      );
      return true;
    } catch (e) {
      if (!mounted) return false;
      state = state.copyWith(
        isActionLoading: false,
        error: AppException.from(e),
      );
      return false;
    }
  }

  Future<bool> reject({
    required String reason,
    String? adminNotes,
  }) async {
    state = state.copyWith(isActionLoading: true, clearError: true);
    try {
      final updated = await _repository.reject(
        applicationId,
        RejectApplicationInput(
          reason: reason,
          adminNotes: adminNotes,
        ),
      );
      if (!mounted) return false;
      state = state.copyWith(
        detail: updated,
        isActionLoading: false,
        actionSuccessMessage: 'Case rejected',
      );
      return true;
    } catch (e) {
      if (!mounted) return false;
      state = state.copyWith(
        isActionLoading: false,
        error: AppException.from(e),
      );
      return false;
    }
  }

  Future<bool> complete({String? completionNote}) async {
    state = state.copyWith(isActionLoading: true, clearError: true);
    try {
      final updated = await _repository.complete(
        applicationId,
        input: CompleteApplicationInput(completionNote: completionNote),
      );
      if (!mounted) return false;
      state = state.copyWith(
        detail: updated,
        isActionLoading: false,
        actionSuccessMessage: 'Case completed successfully',
      );
      return true;
    } catch (e) {
      if (!mounted) return false;
      state = state.copyWith(
        isActionLoading: false,
        error: AppException.from(e),
      );
      return false;
    }
  }

  Future<bool> reopen({required String reason}) async {
    state = state.copyWith(isActionLoading: true, clearError: true);
    try {
      final updated = await _repository.reopenTask(
        applicationId,
        ReopenTaskInput(reason: reason),
      );
      if (!mounted) return false;
      state = state.copyWith(
        detail: updated,
        isActionLoading: false,
        actionSuccessMessage: 'Case reopened',
      );
      return true;
    } catch (e) {
      if (!mounted) return false;
      state = state.copyWith(
        isActionLoading: false,
        error: AppException.from(e),
      );
      return false;
    }
  }

  Future<bool> requeueAi() async {
    state = state.copyWith(isActionLoading: true, clearError: true);
    try {
      await _repository.requeueAi(applicationId);
      if (!mounted) return false;
      await load(showLoading: false);
      state = state.copyWith(
        isActionLoading: false,
        actionSuccessMessage: 'Re-queued for AI pipeline processing',
      );
      return true;
    } catch (e) {
      if (!mounted) return false;
      state = state.copyWith(
        isActionLoading: false,
        error: AppException.from(e),
      );
      return false;
    }
  }

  @override
  void dispose() {
    _stopPolling();
    super.dispose();
  }
}

/// Auto-disposing family provider for [ReceptionCaseDetailController].
final receptionCaseDetailControllerProvider = StateNotifierProvider.autoDispose
    .family<ReceptionCaseDetailController, ReceptionCaseDetailState, String>(
  (ref, id) {
    final repository = ref.watch(receptionRepositoryProvider);
    // StateNotifierProvider disposes the notifier itself; calling dispose again
    // via ref.onDispose would trigger a "used after dispose" assertion.
    return ReceptionCaseDetailController(repository, id);
  },
);
