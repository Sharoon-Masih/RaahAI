import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/router/app_router.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/storage/token_storage.dart';
import '../../../core/widgets/role_shells.dart';
import '../../notifications/application/push_service.dart';
import '../data/auth_repository.dart';
import 'session_controller.dart';

/// Holds the active device FCM token once registered (populated in Phase 3 T3.2).
final currentFcmTokenProvider = StateProvider<String?>((ref) => null);

/// Monotonic epoch incremented on logout so feature providers watching it
/// automatically discard cached user data on account switch.
final sessionEpochProvider = StateProvider<int>((ref) => 0);

/// Coordinates full logout: backend token revocation, local storage wipe,
/// provider state reset, and navigation to `/login`.
class LogoutController extends StateNotifier<bool> {
  LogoutController(this._ref) : super(false);

  final Ref _ref;

  /// Signs the user out cleanly. Best-effort calls `POST /auth/logout` with
  /// `refresh_token` and `fcm_token`, then always wipes local storage, resets
  /// session/feature providers, and navigates to `/login`.
  Future<void> logout({String? noticeMessage}) async {
    if (state) return;
    state = true;

    try {
      final tokenStorage = _ref.read(tokenStorageProvider);
      final refreshToken = await tokenStorage.readRefreshToken();
      final fcmToken = _ref.read(currentFcmTokenProvider);

      // Deactivate device registration before revoking auth tokens.
      await _ref.read(pushServiceProvider).deactivateCurrentDevice();

      try {
        await _ref.read(authRepositoryProvider).logout(
              refreshToken: refreshToken,
              fcmToken: fcmToken,
            );
      } catch (_) {
        // Best-effort revocation: even if offline or token already expired,
        // local credentials and state must still be wiped completely.
      }

      await _ref
          .read(sessionControllerProvider.notifier)
          .signOut(message: noticeMessage);

      // Reset shared/feature state providers.
      _ref.read(currentFcmTokenProvider.notifier).state = null;
      _ref.read(shellRoleProvider.notifier).state = ShellRole.applicant;
      _ref.read(sessionEpochProvider.notifier).state++;

      _ref.read(appRouterProvider).go(AppRoutes.login);
    } finally {
      if (mounted) {
        state = false;
      }
    }
  }
}

/// Provider exposing [LogoutController] (`true` while logout is in flight).
final logoutControllerProvider =
    StateNotifierProvider<LogoutController, bool>((ref) {
  return LogoutController(ref);
});
