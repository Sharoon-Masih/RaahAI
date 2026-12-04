import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:raahai/core/network/app_exception.dart';
import 'package:raahai/features/reception/data/models/volunteer_models.dart';
import 'package:raahai/features/reception/data/volunteers_repository.dart';

/// State for registering a new field volunteer.
class CreateVolunteerState {
  const CreateVolunteerState({
    this.isSubmitting = false,
    this.errorMessage,
    this.createdVolunteer,
  });

  final bool isSubmitting;
  final String? errorMessage;
  final Volunteer? createdVolunteer;

  CreateVolunteerState copyWith({
    bool? isSubmitting,
    String? errorMessage,
    Volunteer? createdVolunteer,
    bool clearError = false,
  }) {
    return CreateVolunteerState(
      isSubmitting: isSubmitting ?? this.isSubmitting,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      createdVolunteer: createdVolunteer ?? this.createdVolunteer,
    );
  }
}

/// Controller managing registration of a new field volunteer.
class CreateVolunteerController extends StateNotifier<CreateVolunteerState> {
  CreateVolunteerController(this._repository)
      : super(const CreateVolunteerState());

  final VolunteersRepository _repository;

  /// Submits the volunteer creation request.
  Future<Volunteer?> submit(CreateVolunteerInput input) async {
    state = state.copyWith(isSubmitting: true, clearError: true);
    try {
      final volunteer = await _repository.createVolunteer(input);
      state = state.copyWith(
        isSubmitting: false,
        createdVolunteer: volunteer,
      );
      return volunteer;
    } on AppException catch (e) {
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: e.message,
      );
      return null;
    } catch (e) {
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: 'Failed to create volunteer: $e',
      );
      return null;
    }
  }

  /// Resets state for a new form submission.
  void reset() {
    state = const CreateVolunteerState();
  }
}

final createVolunteerControllerProvider =
    StateNotifierProvider.autoDispose<CreateVolunteerController, CreateVolunteerState>(
  (ref) {
    return CreateVolunteerController(ref.watch(volunteersRepositoryProvider));
  },
);
