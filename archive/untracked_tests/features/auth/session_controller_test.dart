// test/features/auth/session_controller_test.dart

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_app/core/storage/token_storage.dart';
import 'package:flutter_app/features/auth/application/session_controller.dart';
import 'package:flutter_app/features/auth/data/models/user_model.dart';

class FakeTokenStorage extends TokenStorage {
  String? _access;
  String? _refresh;
  User? _user;

  @override
  Future<void> saveTokens({required String accessToken, required String refreshToken}) async {
    _access = accessToken;
    _refresh = refreshToken;
  }

  @override
  Future<void> saveUser(User user) async {
    _user = user;
  }

  @override
  Future<String?> getAccessToken() async => _access;

  @override
  Future<String?> getRefreshToken() async => _refresh;

  @override
  Future<User?> getUser() async => _user;

  @override
  Future<void> clearAll() async {
    _access = null;
    _refresh = null;
    _user = null;
  }
}

void main() {
  group('SessionController Tests', () {
    late FakeTokenStorage fakeStorage;
    late SessionController controller;

    const testUser = User(
      id: 'uuid-1234',
      fullName: 'Ahmed Khan',
      phone: '+923001112233',
      email: 'ahmed@example.com',
      role: 'APPLICANT',
    );

    setUp(() {
      fakeStorage = FakeTokenStorage();
      controller = SessionController(fakeStorage);
    });

    test('initial state is SessionInitial', () {
      expect(controller.state, isA<SessionInitial>());
      expect(controller.isAuthenticated, false);
      expect(controller.currentUser, isNull);
    });

    test('restoreSession emits SessionUnauthenticated when no data in storage', () async {
      await controller.restoreSession();
      expect(controller.state, isA<SessionUnauthenticated>());
      expect(controller.isAuthenticated, false);
    });

    test('restoreSession emits SessionAuthenticated when tokens and user exist', () async {
      await fakeStorage.saveTokens(accessToken: 'access_123', refreshToken: 'refresh_123');
      await fakeStorage.saveUser(testUser);

      await controller.restoreSession();

      expect(controller.state, isA<SessionAuthenticated>());
      expect(controller.isAuthenticated, true);
      expect(controller.currentUser?.fullName, 'Ahmed Khan');
      expect(controller.currentRole, 'APPLICANT');
    });

    test('setAuthenticated persists data and updates state', () async {
      await controller.setAuthenticated(
        user: testUser,
        accessToken: 'access_abc',
        refreshToken: 'refresh_xyz',
      );

      expect(controller.state, isA<SessionAuthenticated>());
      final authState = controller.state as SessionAuthenticated;
      expect(authState.user.id, 'uuid-1234');
      expect(authState.accessToken, 'access_abc');
      expect(await fakeStorage.getAccessToken(), 'access_abc');
      expect(await fakeStorage.getUser(), isNotNull);
    });

    test('updateCurrentUser updates user data in state', () async {
      await controller.setAuthenticated(
        user: testUser,
        accessToken: 'acc',
        refreshToken: 'ref',
      );

      final updatedUser = testUser.copyWith(fullName: 'Ahmed Updated');
      await controller.updateCurrentUser(updatedUser);

      expect(controller.currentUser?.fullName, 'Ahmed Updated');
    });

    test('clearSession wipes storage and emits SessionUnauthenticated', () async {
      await controller.setAuthenticated(
        user: testUser,
        accessToken: 'acc',
        refreshToken: 'ref',
      );
      expect(controller.isAuthenticated, true);

      await controller.clearSession(reason: 'User logged out');

      expect(controller.state, isA<SessionUnauthenticated>());
      final unauthState = controller.state as SessionUnauthenticated;
      expect(unauthState.reason, 'User logged out');
      expect(await fakeStorage.getAccessToken(), isNull);
      expect(await fakeStorage.getUser(), isNull);
    });
  });
}
