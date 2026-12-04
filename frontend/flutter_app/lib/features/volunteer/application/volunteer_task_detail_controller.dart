import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/app_exception.dart';
import '../../auth/application/logout_controller.dart';
import '../../auth/application/session_controller.dart';
import '../../notifications/application/push_message_handler.dart';
import '../data/models/volunteer_task_models.dart';
import '../data/volunteer_tasks_repository.dart';
import 'volunteer_home_controller.dart';
import 'volunteer_tasks_controller.dart';

/// State for the Volunteer Task Detail screen (`/volunteer/tasks/:dispatchId`).
@immutable
class VolunteerTaskDetailState {
  const VolunteerTaskDetailState({
    this.task,
    this.isLoading = false,
    this.isStarting = false,
    this.error,
    this.actionError,
  });

  final VolunteerTask? task;
  final bool isLoading;
  final bool isStarting;
  final AppException? error;
  final AppException? actionError;

  VolunteerTaskDetailState copyWith({
    VolunteerTask? task,
    bool? isLoading,
    bool? isStarting,
    AppException? error,
    bool clearError = false,
    AppException? actionError,
    bool clearActionError = false,
  }) {
    return VolunteerTaskDetailState(
      task: task ?? this.task,
      isLoading: isLoading ?? this.isLoading,
      isStarting: isStarting ?? this.isStarting,
      error: clearError ? null : (error ?? this.error),
      actionError: clearActionError ? null : (actionError ?? this.actionError),
    );
  }
}

/// Manages fetching task details and starting an assigned task (`POST /volunteer/tasks/{id}/start`).
class VolunteerTaskDetailController
    extends StateNotifier<VolunteerTaskDetailState> {
  VolunteerTaskDetailController(this._ref, this._repository, this.dispatchId)
      : super(const VolunteerTaskDetailState());

  final Ref _ref;
  final VolunteerTasksRepository _repository;
  final String dispatchId;

  /// Loads `GET /volunteer/tasks/{dispatch_id}`.
  Future<void> load({bool showLoading = true}) async {
    if (!_ref.read(sessionControllerProvider).isSignedIn) return;

    if (showLoading) {
      state = state.copyWith(
        isLoading: true,
        clearError: true,
        clearActionError: true,
      );
    } else {
      state = state.copyWith(clearError: true, clearActionError: true);
    }

    try {
      final task = await _repository.getTaskDetail(dispatchId);
      if (!mounted) return;
      state = state.copyWith(
        task: task,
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

  /// Marks an ASSIGNED task as IN_PROGRESS and refreshes Volunteer Home / List.
  /// Returns the updated [VolunteerTask] on success, or null on failure.
  Future<VolunteerTask?> startTask() async {
    if (state.isStarting) return null;
    state = state.copyWith(isStarting: true, clearActionError: true);

    try {
      final updated = await _repository.startTask(dispatchId);
      if (!mounted) return updated;
      state = state.copyWith(
        task: updated,
        isStarting: false,
        clearActionError: true,
      );
      // Refresh volunteer home and task list in background so counts stay in sync.
      unawaited(
        _ref.read(volunteerHomeControllerProvider.notifier).load(showLoading: false),
      );
      unawaited(
        _ref.read(volunteerTasksControllerProvider.notifier).refresh(showLoading: false),
      );
      return updated;
    } catch (e) {
      if (!mounted) return null;
      state = state.copyWith(
        isStarting: false,
        actionError: AppException.from(e),
      );
      return null;
    }
  }
}

/// Family provider for [VolunteerTaskDetailController] keyed by `dispatchId`.
final volunteerTaskDetailControllerProvider = StateNotifierProvider.autoDispose
    .family<VolunteerTaskDetailController, VolunteerTaskDetailState, String>(
  (ref, dispatchId) {
    ref.watch(sessionEpochProvider);
    final repo = ref.watch(volunteerTasksRepositoryProvider);
    final controller = VolunteerTaskDetailController(ref, repo, dispatchId);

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
