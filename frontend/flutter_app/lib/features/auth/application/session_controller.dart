import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/app_exception.dart';
import '../../../core/storage/token_storage.dart';
import '../data/auth_repository.dart';
import '../data/models/user_model.dart';

/// Outcome of a cold-start session restoration attempt.
sealed class SessionRestoreResult {
  const SessionRestoreResult();
}

final class SessionRestored extends SessionRestoreResult {
  const SessionRestored(this.user);
  final User user;
}

final class SessionUnauthenticated extends SessionRestoreResult {
  const SessionUnauthenticated({this.message});
  final String? message;
}

final class SessionRestoreError extends SessionRestoreResult {
  const SessionRestoreError(this.exception);
  final AppException exception;
}

/// Authentication lifecycle state held by [SessionController].
enum AuthStatus {
  unknown,
  signedOut,
  signedIn,
}

/// Global session snapshot containing auth status, active user, and derived role.
@immutable
class SessionState {
  const SessionState({
    this.status = AuthStatus.unknown,
    this.user,
    this.noticeMessage,
  });

  final AuthStatus status;
  final User? user;
  final String? noticeMessage;

  UserRole? get role => user?.role;
  bool get isUnknown => status == AuthStatus.unknown;
  bool get isSignedOut => status == AuthStatus.signedOut;
  bool get isSignedIn => status == AuthStatus.signedIn && user != null;

  SessionState copyWith({
    AuthStatus? status,
    User? user,
    bool clearUser = false,
    String? noticeMessage,
    bool clearNotice = false,
  }) {
    return SessionState(
      status: status ?? this.status,
      user: clearUser ? null : (user ?? this.user),
      noticeMessage: clearNotice ? null : (noticeMessage ?? this.noticeMessage),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is SessionState &&
        other.status == status &&
        other.user == user &&
        other.noticeMessage == noticeMessage;
  }

  @override
  int get hashCode => Object.hash(status, user, noticeMessage);
}

/// Manages current user session state and synchronizes JWT tokens with [TokenStorage].
class SessionController extends StateNotifier<SessionState> {
  SessionController(this._tokenStorage) : super(const SessionState());

  final TokenStorage _tokenStorage;

  /// Checks whether persisted access & refresh tokens exist from a previous run.
  Future<bool> hasStoredTokens() async {
    final pair = await _tokenStorage.readTokenPair();
    return pair != null;
  }

  /// Reads stored access and refresh tokens, if both exist.
  Future<TokenPair?> getStoredTokens() => _tokenStorage.readTokenPair();

  /// Transitions session to [AuthStatus.signedIn] and persists both JWT tokens.
  Future<void> setSignedIn({
    required User user,
    required String accessToken,
    required String refreshToken,
  }) async {
    await _tokenStorage.saveTokens(
      accessToken: accessToken,
      refreshToken: refreshToken,
    );
    state = SessionState(
      status: AuthStatus.signedIn,
      user: user,
    );
  }

  /// Restores [AuthStatus.signedIn] using tokens already saved in secure storage.
  void restoreUser(User user) {
    state = SessionState(
      status: AuthStatus.signedIn,
      user: user,
    );
  }

  /// Updates the active user profile without changing token state.
  void updateUser(User user) {
    if (state.status == AuthStatus.signedIn) {
      state = state.copyWith(user: user);
    }
  }

  /// Persists rotated access + refresh tokens after silent refresh (T2.3).
  Future<void> updateTokens({
    required String accessToken,
    required String refreshToken,
  }) async {
    await _tokenStorage.saveTokens(
      accessToken: accessToken,
      refreshToken: refreshToken,
    );
  }

  /// Wipes tokens from secure storage and marks session as [AuthStatus.signedOut].
  Future<void> signOut({String? message}) async {
    await _tokenStorage.clearTokens();
    state = SessionState(
      status: AuthStatus.signedOut,
      user: null,
      noticeMessage: message,
    );
  }

  /// Clears any transient notice banner message after it has been displayed.
  void clearNotice() {
    if (state.noticeMessage != null) {
      state = state.copyWith(clearNotice: true);
    }
  }

  /// Reads stored tokens and validates the active user via `GET /users/me`.
  /// Handles deactivated accounts (`is_active == false` or 403) and expired sessions.
  Future<SessionRestoreResult> restoreSession(
    AuthRepository authRepository,
  ) async {
    final hasTokens = await hasStoredTokens();
    if (!hasTokens) {
      await signOut();
      return const SessionUnauthenticated();
    }

    try {
      final user = await authRepository.getMe();
      if (!user.isActive) {
        const deactivatedMsg =
            'Your account has been deactivated. Please contact your NGO administrator.';
        await signOut(message: deactivatedMsg);
        return const SessionUnauthenticated(message: deactivatedMsg);
      }

      restoreUser(user);
      return SessionRestored(user);
    } catch (e) {
      final ex = AppException.from(e);
      if (ex is ForbiddenException) {
        const forbiddenMsg =
            'Your account has been deactivated or lacks access. Please contact support.';
        await signOut(message: forbiddenMsg);
        return const SessionUnauthenticated(message: forbiddenMsg);
      }
      if (ex is UnauthorizedException) {
        final msg = ex.message.isNotEmpty
            ? ex.message
            : 'Session expired. Please sign in again.';
        await signOut(message: msg);
        return SessionUnauthenticated(message: msg);
      }
      return SessionRestoreError(ex);
    }
  }
}

/// Global session controller provider watched by router guards, splash, and UI.
final sessionControllerProvider =
    StateNotifierProvider<SessionController, SessionState>((ref) {
  final storage = ref.watch(tokenStorageProvider);
  return SessionController(storage);
});
