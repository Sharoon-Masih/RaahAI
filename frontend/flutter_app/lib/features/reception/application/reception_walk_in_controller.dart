import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/app_exception.dart';
import '../../applicant/data/models/application_models.dart';
import '../data/reception_repository.dart';

/// State of the walk-in / telephone case intake process.
@immutable
class ReceptionWalkInState {
  const ReceptionWalkInState({
    this.isSubmitting = false,
    this.errorMessage,
    this.result,
  });

  final bool isSubmitting;
  final String? errorMessage;
  final SubmitApplicationResult? result;

  ReceptionWalkInState copyWith({
    bool? isSubmitting,
    String? errorMessage,
    SubmitApplicationResult? result,
    bool clearError = false,
    bool clearResult = false,
  }) {
    return ReceptionWalkInState(
      isSubmitting: isSubmitting ?? this.isSubmitting,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      result: clearResult ? null : (result ?? this.result),
    );
  }
}

/// Provides [ReceptionWalkInController].
final receptionWalkInControllerProvider =
    AutoDisposeNotifierProvider<ReceptionWalkInController, ReceptionWalkInState>(
  ReceptionWalkInController.new,
);

/// Controller managing walk-in / telephone intake submissions.
class ReceptionWalkInController extends AutoDisposeNotifier<ReceptionWalkInState> {
  @override
  ReceptionWalkInState build() {
    return const ReceptionWalkInState();
  }

  /// Submits a walk-in application via `POST /reception/applications`.
  Future<SubmitApplicationResult?> submitWalkIn(SubmitApplicationInput input) async {
    if (state.isSubmitting) return null;

    state = state.copyWith(isSubmitting: true, clearError: true);

    try {
      final repo = ref.read(receptionRepositoryProvider);
      final result = await repo.createWalkIn(input);
      state = state.copyWith(
        isSubmitting: false,
        result: result,
      );
      return result;
    } on AppException catch (e) {
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: e.message,
      );
      return null;
    } catch (e) {
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: 'An unexpected error occurred while registering the walk-in case.',
      );
      return null;
    }
  }

  /// Resets the controller state for entering a new case.
  void reset() {
    state = const ReceptionWalkInState();
  }
}
