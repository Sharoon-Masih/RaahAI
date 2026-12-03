import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/app_exception.dart';
import '../../auth/data/models/user_model.dart';
import '../data/admin_models.dart';
import '../data/admin_repository.dart';

/// State representation for staff account creation form.
@immutable
class CreateStaffState {
  const CreateStaffState({
    this.isSubmitting = false,
    this.errorMessage,
    this.createdUser,
  });

  final bool isSubmitting;
  final String? errorMessage;
  final User? createdUser;

  CreateStaffState copyWith({
    bool? isSubmitting,
    String? errorMessage,
    bool clearError = false,
    User? createdUser,
    bool clearCreatedUser = false,
  }) {
    return CreateStaffState(
      isSubmitting: isSubmitting ?? this.isSubmitting,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      createdUser: clearCreatedUser ? null : (createdUser ?? this.createdUser),
    );
  }
}

/// Controller managing staff account provisioning via `/users/staff`.
class CreateStaffController extends StateNotifier<CreateStaffState> {
  CreateStaffController(this._repository) : super(const CreateStaffState());

  final AdminRepository _repository;

  /// Submit new staff account creation request.
  Future<User?> submitStaff(CreateStaffInput input) async {
    state = state.copyWith(isSubmitting: true, clearError: true, clearCreatedUser: true);
    try {
      final user = await _repository.createStaff(input);
      state = state.copyWith(
        isSubmitting: false,
        createdUser: user,
      );
      return user;
    } catch (e) {
      final appEx = AppException.from(e);
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: appEx.message,
      );
      return null;
    }
  }

  /// Reset form state.
  void reset() {
    state = const CreateStaffState();
  }
}

/// State notifier provider for [CreateStaffController].
final createStaffControllerProvider =
    StateNotifierProvider.autoDispose<CreateStaffController, CreateStaffState>((ref) {
  return CreateStaffController(ref.watch(adminRepositoryProvider));
});
