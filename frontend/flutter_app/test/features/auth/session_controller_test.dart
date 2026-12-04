import 'package:flutter_test/flutter_test.dart';
import 'package:raahai/core/storage/token_storage.dart';
import 'package:raahai/features/auth/application/session_controller.dart';
import 'package:raahai/features/auth/data/models/user_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const sampleUserJson = <String, dynamic>{
    'id': 'e4f1d0e9-09d2-4b5b-b581-85e2b16cf41e',
    'full_name': 'Ahmed Raza',
    'email': 'ahmed@example.com',
    'phone': '+923001112233',
    'role': 'APPLICANT',
    'city': 'Karachi',
    'is_active': true,
    'created_at': '2026-12-02T17:50:41.092962',
  };

  group('SecureTokenStorage Tests (T2.2)', () {
    test('Tokens persist across simulated app restart and clear on clearTokens', () async {
      SharedPreferences.setMockInitialValues({});
      final storage1 = SecureTokenStorage(forceWebFallback: true);

      expect(await storage1.readTokenPair(), isNull);

      await storage1.saveTokens(
        accessToken: 'access-jwt-1',
        refreshToken: 'refresh-jwt-1',
      );

      // Simulate cold app restart using a brand new storage instance
      final storage2 = SecureTokenStorage(forceWebFallback: true);
      final restored = await storage2.readTokenPair();
      expect(restored, isNotNull);
      expect(restored!.accessToken, 'access-jwt-1');
      expect(restored.refreshToken, 'refresh-jwt-1');

      await storage2.clearTokens();
      expect(await storage2.readAccessToken(), isNull);
      expect(await storage2.readRefreshToken(), isNull);
      expect(await storage2.readTokenPair(), isNull);
    });
  });

  group('SessionController Tests (T2.2)', () {
    test('Starts unknown, signs in holding user/role, survives restart, wipes on signOut', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = SecureTokenStorage(forceWebFallback: true);
      final controller = SessionController(storage);

      expect(controller.state.status, AuthStatus.unknown);
      expect(controller.state.user, isNull);
      expect(controller.state.role, isNull);
      expect(await controller.hasStoredTokens(), isFalse);

      final user = User.fromJson(sampleUserJson);
      await controller.setSignedIn(
        user: user,
        accessToken: 'access-123',
        refreshToken: 'refresh-456',
      );

      expect(controller.state.status, AuthStatus.signedIn);
      expect(controller.state.isSignedIn, isTrue);
      expect(controller.state.user, user);
      expect(controller.state.role, UserRole.applicant);

      // Simulate new SessionController on app restart reading the same storage
      final restartedStorage = SecureTokenStorage(forceWebFallback: true);
      final restartedController = SessionController(restartedStorage);
      expect(restartedController.state.status, AuthStatus.unknown);
      expect(await restartedController.hasStoredTokens(), isTrue);

      final pair = await restartedController.getStoredTokens();
      expect(pair?.accessToken, 'access-123');
      expect(pair?.refreshToken, 'refresh-456');

      restartedController.restoreUser(user);
      expect(restartedController.state.status, AuthStatus.signedIn);

      // Sign out wipes tokens and sets signedOut
      await restartedController.signOut(message: 'Signed out cleanly');
      expect(restartedController.state.status, AuthStatus.signedOut);
      expect(restartedController.state.user, isNull);
      expect(restartedController.state.role, isNull);
      expect(restartedController.state.noticeMessage, 'Signed out cleanly');
      expect(await restartedController.hasStoredTokens(), isFalse);
    });
  });
}
