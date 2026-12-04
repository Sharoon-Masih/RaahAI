import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/app_exception.dart';
import '../../auth/application/logout_controller.dart';
import '../../auth/application/session_controller.dart';
import '../data/models/volunteer_task_models.dart';
import '../data/proof_upload_service.dart';
import '../data/volunteer_tasks_repository.dart';
import 'volunteer_home_controller.dart';
import 'volunteer_task_detail_controller.dart';
import 'volunteer_tasks_controller.dart';

/// Immutable state for the Submit Proof screen (`/volunteer/tasks/:dispatchId/submit`).
@immutable
class SubmitProofState {
  const SubmitProofState({
    this.task,
    this.isLoadingTask = false,
    this.loadError,
    this.selectedImageBytes,
    this.selectedImageName,
    this.isUploading = false,
    this.uploadProgress = 0.0,
    this.uploadedProofUrl,
    this.uploadNotice,
    this.uploadError,
    this.isSubmitting = false,
    this.submitError,
  });

  final VolunteerTask? task;
  final bool isLoadingTask;
  final AppException? loadError;

  final Uint8List? selectedImageBytes;
  final String? selectedImageName;
  final bool isUploading;
  final double uploadProgress;
  final String? uploadedProofUrl;
  final String? uploadNotice;
  final AppException? uploadError;

  final bool isSubmitting;
  final AppException? submitError;

  bool get hasSelectedImage => selectedImageBytes != null;

  SubmitProofState copyWith({
    VolunteerTask? task,
    bool? isLoadingTask,
    AppException? loadError,
    bool clearLoadError = false,
    Uint8List? selectedImageBytes,
    String? selectedImageName,
    bool clearSelectedImage = false,
    bool? isUploading,
    double? uploadProgress,
    String? uploadedProofUrl,
    bool clearUploadedProofUrl = false,
    String? uploadNotice,
    bool clearUploadNotice = false,
    AppException? uploadError,
    bool clearUploadError = false,
    bool? isSubmitting,
    AppException? submitError,
    bool clearSubmitError = false,
  }) {
    return SubmitProofState(
      task: task ?? this.task,
      isLoadingTask: isLoadingTask ?? this.isLoadingTask,
      loadError: clearLoadError ? null : (loadError ?? this.loadError),
      selectedImageBytes: clearSelectedImage
          ? null
          : (selectedImageBytes ?? this.selectedImageBytes),
      selectedImageName: clearSelectedImage
          ? null
          : (selectedImageName ?? this.selectedImageName),
      isUploading: isUploading ?? this.isUploading,
      uploadProgress: uploadProgress ?? this.uploadProgress,
      uploadedProofUrl: clearUploadedProofUrl
          ? null
          : (uploadedProofUrl ?? this.uploadedProofUrl),
      uploadNotice:
          clearUploadNotice ? null : (uploadNotice ?? this.uploadNotice),
      uploadError: clearUploadError ? null : (uploadError ?? this.uploadError),
      isSubmitting: isSubmitting ?? this.isSubmitting,
      submitError: clearSubmitError ? null : (submitError ?? this.submitError),
    );
  }
}

/// Manages photo selection/upload and completion submission for a volunteer task.
class SubmitProofController extends StateNotifier<SubmitProofState> {
  SubmitProofController(
    this._ref,
    this._repository,
    this._uploadService,
    this.dispatchId,
  ) : super(const SubmitProofState());

  final Ref _ref;
  final VolunteerTasksRepository _repository;
  final ProofUploadService _uploadService;
  final String dispatchId;

  Future<void> loadTask() async {
    if (!_ref.read(sessionControllerProvider).isSignedIn) return;
    state = state.copyWith(isLoadingTask: true, clearLoadError: true);
    try {
      final task = await _repository.getTaskDetail(dispatchId);
      if (!mounted) return;
      state = state.copyWith(
        task: task,
        isLoadingTask: false,
        clearLoadError: true,
      );
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(
        isLoadingTask: false,
        loadError: AppException.from(e),
      );
    }
  }

  /// Stores picked image bytes for instant preview and uploads via [ProofUploadService].
  Future<void> handlePickedImage({
    required Uint8List bytes,
    required String filename,
  }) async {
    state = state.copyWith(
      selectedImageBytes: bytes,
      selectedImageName: filename,
      isUploading: true,
      uploadProgress: 0.05,
      clearUploadedProofUrl: true,
      clearUploadNotice: true,
      clearUploadError: true,
    );

    try {
      final result = await _uploadService.uploadProofImage(
        dispatchId: dispatchId,
        bytes: bytes,
        filename: filename,
        onProgress: (progress) {
          if (!mounted) return;
          state = state.copyWith(uploadProgress: progress);
        },
      );
      if (!mounted) return;
      state = state.copyWith(
        isUploading: false,
        uploadProgress: 1.0,
        uploadedProofUrl: result.proofUrl,
        uploadNotice: result.noticeMessage,
        clearUploadError: true,
      );
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(
        isUploading: false,
        uploadProgress: 0.0,
        uploadError: AppException.from(e),
      );
    }
  }

  /// Clears selected/uploaded photo state.
  void clearImage() {
    state = state.copyWith(
      clearSelectedImage: true,
      clearUploadedProofUrl: true,
      clearUploadNotice: true,
      clearUploadError: true,
      isUploading: false,
      uploadProgress: 0.0,
    );
  }

  /// Submits delivery completion to `POST /volunteer/tasks/{dispatch_id}/submit-completion`.
  Future<VolunteerTask?> submit({
    required String deliveryNote,
    String? manualProofUrl,
  }) async {
    if (state.isSubmitting || state.isUploading) return null;
    state = state.copyWith(isSubmitting: true, clearSubmitError: true);

    final trimmedManual = manualProofUrl?.trim() ?? '';
    final effectiveProofUrl = (state.uploadedProofUrl != null &&
            state.uploadedProofUrl!.trim().isNotEmpty)
        ? state.uploadedProofUrl!.trim()
        : (trimmedManual.isNotEmpty ? trimmedManual : null);

    try {
      final updated = await _repository.submitCompletion(
        dispatchId: dispatchId,
        input: SubmitCompletionInput(
          deliveryNote: deliveryNote.trim(),
          proofUrl: effectiveProofUrl,
        ),
      );
      if (!mounted) return updated;

      state = state.copyWith(
        task: updated,
        isSubmitting: false,
        clearSubmitError: true,
      );

      // Sync home, task list, and task detail state in background.
      unawaited(
        _ref.read(volunteerHomeControllerProvider.notifier).load(
              showLoading: false,
            ),
      );
      unawaited(
        _ref.read(volunteerTasksControllerProvider.notifier).refresh(
              showLoading: false,
            ),
      );
      unawaited(
        _ref
            .read(volunteerTaskDetailControllerProvider(dispatchId).notifier)
            .load(showLoading: false),
      );

      return updated;
    } catch (e) {
      if (!mounted) return null;
      state = state.copyWith(
        isSubmitting: false,
        submitError: AppException.from(e),
      );
      return null;
    }
  }
}

/// Family provider for [SubmitProofController] keyed by `dispatchId`.
final submitProofControllerProvider = StateNotifierProvider.autoDispose
    .family<SubmitProofController, SubmitProofState, String>(
  (ref, dispatchId) {
    ref.watch(sessionEpochProvider);
    final repo = ref.watch(volunteerTasksRepositoryProvider);
    final uploader = ref.watch(proofUploadServiceProvider);
    return SubmitProofController(ref, repo, uploader, dispatchId);
  },
);
