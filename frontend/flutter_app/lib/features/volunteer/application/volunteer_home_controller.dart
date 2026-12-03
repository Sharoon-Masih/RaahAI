import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/app_exception.dart';
import '../../auth/application/logout_controller.dart';
import '../../auth/application/session_controller.dart';
import '../../notifications/application/push_message_handler.dart';
import '../data/models/volunteer_task_models.dart';
import '../data/volunteer_tasks_repository.dart';

/// State for the Volunteer Home screen.
@immutable
class VolunteerHomeState {
  const VolunteerHomeState({
    this.tasks = const [],
    this.isLoading = false,
    this.error,
  });

  final List<VolunteerTask> tasks;
  final bool isLoading;
  final AppException? error;

  /// Tasks assigned to the volunteer but not yet started.
  int get assignedCount => tasks
      .where((t) => t.dispatchStatus == VolunteerTaskStatus.assigned)
      .length;

  /// Tasks currently in progress.
  int get inProgressCount => tasks
      .where((t) => t.dispatchStatus == VolunteerTaskStatus.inProgress)
      .length;

  /// Tasks submitted by the volunteer waiting for reception verification.
  int get waitingForVerificationCount => tasks
      .where((t) => t.dispatchStatus == VolunteerTaskStatus.deliverySubmitted)
      .length;

  /// Completed tasks.
  int get completedCount => tasks
      .where((t) => t.dispatchStatus == VolunteerTaskStatus.completed)
      .length;

  /// Active tasks (either in progress or assigned).
  int get totalActiveCount => assignedCount + inProgressCount;

  /// The highest priority actionable task for the volunteer.
  /// 1. Currently active task in progress.
  /// 2. Assigned task with immediate time sensitivity or highest severity.
  /// 3. Most recently updated task waiting verification or any active assignment.
  VolunteerTask? get nextTask {
    // 1. If a task is in progress, that's what the volunteer is actively working on.
    final inProgress = tasks
        .where((t) => t.dispatchStatus == VolunteerTaskStatus.inProgress)
        .toList();
    if (inProgress.isNotEmpty) {
      return inProgress.first;
    }

    // 2. If there are assigned tasks, prioritize IMMEDIATE time sensitivity or highest severity.
    final assigned = tasks
        .where((t) => t.dispatchStatus == VolunteerTaskStatus.assigned)
        .toList();
    if (assigned.isNotEmpty) {
      assigned.sort((a, b) {
        final aImmediate =
            a.timeSensitivity?.toUpperCase() == 'IMMEDIATE' ? 1 : 0;
        final bImmediate =
            b.timeSensitivity?.toUpperCase() == 'IMMEDIATE' ? 1 : 0;
        if (aImmediate != bImmediate) {
          return bImmediate.compareTo(aImmediate);
        }
        final aScore = a.severityScore ?? 0.0;
        final bScore = b.severityScore ?? 0.0;
        if (aScore != bScore) {
          return bScore.compareTo(aScore);
        }
        return a.assignedAt.compareTo(b.assignedAt);
      });
      return assigned.first;
    }

    // 3. Fallback: task waiting for verification if no pending action required.
    final waiting = tasks
        .where((t) => t.dispatchStatus == VolunteerTaskStatus.deliverySubmitted)
        .toList();
    if (waiting.isNotEmpty) {
      return waiting.first;
    }

    return tasks.isNotEmpty ? tasks.first : null;
  }

  /// Recent tasks (up to 5) for quick overview.
  List<VolunteerTask> get recentTasks {
    if (tasks.isEmpty) return const [];
    // Prioritize active and waiting verification over completed/cancelled
    final sorted = List<VolunteerTask>.from(tasks)
      ..sort((a, b) {
        final aActive = (a.dispatchStatus == VolunteerTaskStatus.inProgress ||
                a.dispatchStatus == VolunteerTaskStatus.assigned)
            ? 0
            : (a.dispatchStatus == VolunteerTaskStatus.deliverySubmitted ? 1 : 2);
        final bActive = (b.dispatchStatus == VolunteerTaskStatus.inProgress ||
                b.dispatchStatus == VolunteerTaskStatus.assigned)
            ? 0
            : (b.dispatchStatus == VolunteerTaskStatus.deliverySubmitted ? 1 : 2);
        if (aActive != bActive) {
          return aActive.compareTo(bActive);
        }
        return b.assignedAt.compareTo(a.assignedAt);
      });
    return sorted.take(5).toList();
  }

  VolunteerHomeState copyWith({
    List<VolunteerTask>? tasks,
    bool? isLoading,
    AppException? error,
    bool clearError = false,
  }) {
    return VolunteerHomeState(
      tasks: tasks ?? this.tasks,
      isLoading: isLoading ?? this.isLoading,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

/// Controller managing Volunteer Home dashboard state and updates.
class VolunteerHomeController extends StateNotifier<VolunteerHomeState> {
  VolunteerHomeController(this._ref, this._repository)
      : super(const VolunteerHomeState());

  final Ref _ref;
  final VolunteerTasksRepository _repository;

  /// Loads tasks assigned to the authenticated volunteer.
  Future<void> load({bool showLoading = true}) async {
    if (!_ref.read(sessionControllerProvider).isSignedIn) return;

    if (showLoading) {
      state = state.copyWith(isLoading: true, clearError: true);
    } else {
      state = state.copyWith(clearError: true);
    }

    try {
      final page = await _repository.listMyTasks(
        filter: const VolunteerTaskListFilter(limit: 50),
      );
      if (!mounted) return;
      state = state.copyWith(
        tasks: page.data,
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

/// Provider for [VolunteerHomeController]. Reloads on sign-in/out and push arrival.
final volunteerHomeControllerProvider =
    StateNotifierProvider<VolunteerHomeController, VolunteerHomeState>((ref) {
  ref.watch(sessionEpochProvider);
  final repo = ref.watch(volunteerTasksRepositoryProvider);
  final controller = VolunteerHomeController(ref, repo);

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
