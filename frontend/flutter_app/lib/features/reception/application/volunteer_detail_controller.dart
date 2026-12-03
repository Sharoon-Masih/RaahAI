import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:raahai/core/network/app_exception.dart';
import 'package:raahai/features/reception/data/models/volunteer_models.dart';
import 'package:raahai/features/reception/data/volunteers_repository.dart';

/// State representation for an individual volunteer dossier.
class VolunteerDetailState {
  const VolunteerDetailState({
    this.isLoading = false,
    this.isActionLoading = false,
    this.volunteer,
    this.errorMessage,
    this.actionMessage,
  });

  final bool isLoading;
  final bool isActionLoading;
  final Volunteer? volunteer;
  final String? errorMessage;
  final String? actionMessage;

  VolunteerDetailState copyWith({
    bool? isLoading,
    bool? isActionLoading,
    Volunteer? volunteer,
    String? errorMessage,
    String? actionMessage,
    bool clearError = false,
    bool clearActionMessage = false,
  }) {
    return VolunteerDetailState(
      isLoading: isLoading ?? this.isLoading,
      isActionLoading: isActionLoading ?? this.isActionLoading,
      volunteer: volunteer ?? this.volunteer,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      actionMessage:
          clearActionMessage ? null : (actionMessage ?? this.actionMessage),
    );
  }
}

/// Controller managing a single volunteer's profile, availability, and account.
class VolunteerDetailController extends StateNotifier<VolunteerDetailState> {
  VolunteerDetailController(this._volunteerId, this._repository)
      : super(const VolunteerDetailState()) {
    load();
  }

  final String _volunteerId;
  final VolunteersRepository _repository;

  /// Loads volunteer details from API.
  Future<void> load() async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final volunteer = await _repository.getVolunteer(_volunteerId);
      state = state.copyWith(isLoading: false, volunteer: volunteer);
    } on AppException catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.message);
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Failed to load volunteer: $e',
      );
    }
  }

  /// Toggles field availability between Available and Unavailable.
  Future<bool> toggleAvailability() async {
    final current = state.volunteer;
    if (current == null) return false;

    state = state.copyWith(isActionLoading: true, clearError: true);
    try {
      final updated = await _repository.updateVolunteer(
        _volunteerId,
        UpdateVolunteerInput(isAvailable: !current.isAvailable),
      );
      state = state.copyWith(
        isActionLoading: false,
        volunteer: updated,
        actionMessage: updated.isAvailable
            ? 'Volunteer marked as Available for field missions.'
            : 'Volunteer marked as Unavailable / Off-duty.',
      );
      return true;
    } on AppException catch (e) {
      state = state.copyWith(isActionLoading: false, errorMessage: e.message);
      return false;
    } catch (e) {
      state = state.copyWith(
        isActionLoading: false,
        errorMessage: 'Failed to toggle availability: $e',
      );
      return false;
    }
  }

  /// Provisions a mobile app login account for this volunteer.
  Future<bool> createAccount(String password) async {
    state = state.copyWith(isActionLoading: true, clearError: true);
    try {
      final updated = await _repository.createVolunteerAccount(
        _volunteerId,
        CreateVolunteerAccountInput(password: password),
      );
      state = state.copyWith(
        isActionLoading: false,
        volunteer: updated,
        actionMessage: 'Mobile app login account created successfully.',
      );
      return true;
    } on AppException catch (e) {
      state = state.copyWith(isActionLoading: false, errorMessage: e.message);
      return false;
    } catch (e) {
      state = state.copyWith(
        isActionLoading: false,
        errorMessage: 'Failed to create login account: $e',
      );
      return false;
    }
  }

  /// Updates volunteer profile information.
  Future<bool> updateProfile(UpdateVolunteerInput input) async {
    state = state.copyWith(isActionLoading: true, clearError: true);
    try {
      final updated = await _repository.updateVolunteer(_volunteerId, input);
      state = state.copyWith(
        isActionLoading: false,
        volunteer: updated,
        actionMessage: 'Volunteer profile updated successfully.',
      );
      return true;
    } on AppException catch (e) {
      state = state.copyWith(isActionLoading: false, errorMessage: e.message);
      return false;
    } catch (e) {
      state = state.copyWith(
        isActionLoading: false,
        errorMessage: 'Failed to update profile: $e',
      );
      return false;
    }
  }

  /// Deactivates / deletes volunteer if they have 0 active cases.
  Future<bool> deleteVolunteer() async {
    state = state.copyWith(isActionLoading: true, clearError: true);
    try {
      await _repository.deleteVolunteer(_volunteerId);
      state = state.copyWith(
        isActionLoading: false,
        actionMessage: 'Volunteer deactivated successfully.',
      );
      return true;
    } on AppException catch (e) {
      state = state.copyWith(isActionLoading: false, errorMessage: e.message);
      return false;
    } catch (e) {
      state = state.copyWith(
        isActionLoading: false,
        errorMessage: 'Failed to deactivate volunteer: $e',
      );
      return false;
    }
  }

  void clearMessages() {
    state = state.copyWith(clearError: true, clearActionMessage: true);
  }
}

final volunteerDetailControllerProvider = StateNotifierProvider.autoDispose
    .family<VolunteerDetailController, VolunteerDetailState, String>(
  (ref, volunteerId) {
    return VolunteerDetailController(
      volunteerId,
      ref.watch(volunteersRepositoryProvider),
    );
  },
);
