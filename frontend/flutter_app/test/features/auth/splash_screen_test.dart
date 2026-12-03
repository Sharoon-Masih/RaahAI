import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:raahai/core/network/dio_client.dart';
import 'package:raahai/core/router/app_router.dart';
import 'package:raahai/core/router/app_routes.dart';
import 'package:raahai/core/storage/token_storage.dart';
import 'package:raahai/core/theme/app_theme.dart';
import 'package:raahai/core/widgets/error_state.dart';
import 'package:raahai/features/auth/application/session_controller.dart';
import 'package:raahai/features/auth/data/auth_repository.dart';
import 'package:raahai/features/auth/data/models/user_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SplashStubAdapter implements HttpClientAdapter {
  _SplashStubAdapter(this.onFetch);

  final Future<ResponseBody> Function(RequestOptions options) onFetch;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) =>
      onFetch(options);
}

ResponseBody _json(int status, Map<String, dynamic> body) {
  return ResponseBody.fromString(
    jsonEncode(body),
    status,
    headers: const <String, List<String>>{
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Splash & Session Restore Tests (T2.5)', () {
    test('Cold start with no stored tokens signs out cleanly', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = SecureTokenStorage(forceWebFallback: true);
      final controller = SessionController(storage);
      final repo = AuthRepository(
        createDioClient(
          httpClientAdapter: _SplashStubAdapter(
            (_) async => _json(500, {'detail': 'Should not be called'}),
          ),
        ),
      );

      final result = await controller.restoreSession(repo);
      expect(result, isA<SessionUnauthenticated>());
      expect(controller.state.status, AuthStatus.signedOut);
    });

    for (final roleCase in [
      (role: 'APPLICANT', expectedEnum: UserRole.applicant, home: AppRoutes.applicantHome),
      (role: 'VOLUNTEER', expectedEnum: UserRole.volunteer, home: AppRoutes.volunteerHome),
      (role: 'RECEPTION', expectedEnum: UserRole.reception, home: AppRoutes.receptionDashboard),
      (role: 'ADMIN', expectedEnum: UserRole.admin, home: AppRoutes.receptionDashboard),
    ]) {
      test('Cold start restores ${roleCase.role} and maps to ${roleCase.home}', () async {
        SharedPreferences.setMockInitialValues({});
        final storage = SecureTokenStorage(forceWebFallback: true);
        await storage.saveTokens(
          accessToken: 'stored-access',
          refreshToken: 'stored-refresh',
        );

        final controller = SessionController(storage);
        final repo = AuthRepository(
          createDioClient(
            httpClientAdapter: _SplashStubAdapter(
              (_) async => _json(200, {
                'id': 'u-1',
                'full_name': 'Seed User',
                'email': 'seed@raahai.org',
                'role': roleCase.role,
                'is_active': true,
              }),
            ),
          ),
        );

        final result = await controller.restoreSession(repo);
        expect(result, isA<SessionRestored>());
        final restored = result as SessionRestored;
        expect(restored.user.role, roleCase.expectedEnum);
        expect(AppRoutes.homeForRole(restored.user.role), roleCase.home);
        expect(controller.state.status, AuthStatus.signedIn);
      });
    }

    test('Deactivated user (is_active: false) wipes tokens and returns message', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = SecureTokenStorage(forceWebFallback: true);
      await storage.saveTokens(accessToken: 'a', refreshToken: 'r');
      final controller = SessionController(storage);

      final repo = AuthRepository(
        createDioClient(
          httpClientAdapter: _SplashStubAdapter(
            (_) async => _json(200, {
              'id': 'u-2',
              'full_name': 'Disabled User',
              'role': 'APPLICANT',
              'is_active': false,
            }),
          ),
        ),
      );

      final result = await controller.restoreSession(repo);
      expect(result, isA<SessionUnauthenticated>());
      final unauth = result as SessionUnauthenticated;
      expect(unauth.message?.toLowerCase(), contains('deactivated'));
      expect(controller.state.status, AuthStatus.signedOut);
      expect(await storage.readTokenPair(), isNull);
    });

    test('403 Forbidden wipes tokens and returns deactivated message', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = SecureTokenStorage(forceWebFallback: true);
      await storage.saveTokens(accessToken: 'a', refreshToken: 'r');
      final controller = SessionController(storage);

      final repo = AuthRepository(
        createDioClient(
          httpClientAdapter: _SplashStubAdapter(
            (_) async => _json(403, {
              'success': false,
              'error': 'FORBIDDEN',
              'detail': 'Account disabled',
            }),
          ),
        ),
      );

      final result = await controller.restoreSession(repo);
      expect(result, isA<SessionUnauthenticated>());
      expect(controller.state.status, AuthStatus.signedOut);
      expect(await storage.readTokenPair(), isNull);
    });

    testWidgets('SplashScreen shows ErrorState on network failure and keeps tokens', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final storage = SecureTokenStorage(forceWebFallback: true);
      await storage.saveTokens(accessToken: 'a', refreshToken: 'r');

      final repo = AuthRepository(
        createDioClient(
          httpClientAdapter: _SplashStubAdapter(
            (_) async => throw DioException(
              requestOptions: RequestOptions(path: '/users/me'),
              type: DioExceptionType.connectionError,
            ),
          ),
        ),
      );

      final router = createAppRouter(initialLocation: AppRoutes.splash);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            tokenStorageProvider.overrideWithValue(storage),
            authRepositoryProvider.overrideWithValue(repo),
          ],
          child: MaterialApp.router(
            theme: AppTheme.light,
            routerConfig: router,
          ),
        ),
      );

      await tester.pumpAndSettle();
      expect(find.byType(ErrorState), findsOneWidget);
      expect(find.text('Try Again'), findsOneWidget);
      expect(await storage.readTokenPair(), isNotNull);
    });
  });
}
