import 'package:go_router/go_router.dart';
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
import 'package:raahai/core/widgets/role_shells.dart';
import 'package:raahai/features/auth/application/logout_controller.dart';
import 'package:raahai/features/auth/application/session_controller.dart';
import 'package:raahai/features/auth/data/auth_repository.dart';
import 'package:raahai/features/auth/data/models/user_model.dart';
import 'package:raahai/features/auth/presentation/login_screen.dart';
import 'package:raahai/features/notifications/data/notifications_repository.dart';
import 'package:raahai/features/volunteer/data/volunteer_tasks_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _LogoutStubAdapter implements HttpClientAdapter {
  _LogoutStubAdapter(this.onFetch);

  final Future<ResponseBody> Function(
    RequestOptions options,
    Map<String, dynamic>? body,
  ) onFetch;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    Map<String, dynamic>? decoded;
    if (requestStream != null) {
      final bytes = await requestStream.expand((e) => e).toList();
      if (bytes.isNotEmpty) {
        decoded = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      }
    }
    return onFetch(options, decoded);
  }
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

  const sampleUser = User(
    id: 'u-1',
    fullName: 'Tariq Mahmood',
    email: 'tariq.vol@raahai.org',
    role: UserRole.volunteer,
    isActive: true,
  );

  group('LogoutController Tests (T2.9)', () {
    testWidgets('Calls POST /auth/logout with refresh+fcm tokens, clears storage, resets providers, blocks protected routes', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final storage = SecureTokenStorage(forceWebFallback: true);
      await storage.saveTokens(
        accessToken: 'acc-1',
        refreshToken: 'ref-secret-1',
      );

      Map<String, dynamic>? capturedLogoutBody;
      final dio = createDioClient(
        httpClientAdapter: _LogoutStubAdapter((options, body) async {
          if (options.uri.path.endsWith('/auth/logout')) {
            capturedLogoutBody = body;
            return _json(200, {'success': true});
          }
          if (options.uri.path.endsWith('/notifications') ||
              options.uri.path.endsWith('/volunteer/tasks')) {
            return _json(200, {
              'pagination': {
                'page': 1,
                'limit': 20,
                'total_records': 0,
                'total_pages': 0,
                'has_next': false,
                'has_prev': false,
              },
              'unread_count': 0,
              'data': <dynamic>[],
            });
          }
          return _json(404, {'detail': 'Unexpected'});
        }),
      );
      final repo = AuthRepository(dio);
      final tasksRepo = VolunteerTasksRepository(dio);
      final notifRepo = NotificationsRepository(dio);

      late WidgetRef capturedRef;
      final container = ProviderContainer(
        overrides: [
          tokenStorageProvider.overrideWithValue(storage),
          authRepositoryProvider.overrideWithValue(repo),
          volunteerTasksRepositoryProvider.overrideWithValue(tasksRepo),
          notificationsRepositoryProvider.overrideWithValue(notifRepo),
        ],
      );
      addTearDown(container.dispose);

      await container.read(sessionControllerProvider.notifier).setSignedIn(
            user: sampleUser,
            accessToken: 'acc-1',
            refreshToken: 'ref-secret-1',
          );
      container.read(currentFcmTokenProvider.notifier).state = 'fcm-device-99';
      container.read(shellRoleProvider.notifier).state = ShellRole.volunteer;
      final initialEpoch = container.read(sessionEpochProvider);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: Consumer(
            builder: (context, ref, _) {
              capturedRef = ref;
              final router = ref.watch(appRouterProvider);
              return MaterialApp.router(
                theme: AppTheme.light,
                routerConfig: router,
              );
            },
          ),
        ),
      );
      for (var i = 0; i < 15; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      // Verify user starts on volunteer home
      expect(GoRouter.of(tester.element(find.byType(Navigator).first)).routeInformationProvider.value.uri.path, AppRoutes.volunteerHome);

      // Perform logout
      await capturedRef.read(logoutControllerProvider.notifier).logout();
      for (var i = 0; i < 15; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      // 1. API called with refresh_token and fcm_token
      expect(capturedLogoutBody?['refresh_token'], 'ref-secret-1');
      expect(capturedLogoutBody?['fcm_token'], 'fcm-device-99');

      // 2. Storage wiped & session signed out
      expect(await storage.readTokenPair(), isNull);
      expect(container.read(sessionControllerProvider).status, AuthStatus.signedOut);

      // 3. Providers reset
      expect(container.read(currentFcmTokenProvider), isNull);
      expect(container.read(shellRoleProvider), ShellRole.applicant);
      expect(container.read(sessionEpochProvider), initialEpoch + 1);

      // 4. Landed on /login and cannot navigate back to protected routes
      expect(find.byType(LoginScreen), findsOneWidget);
      container.read(appRouterProvider).go(AppRoutes.volunteerHome);
      for (var i = 0; i < 15; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byType(LoginScreen), findsOneWidget);
    });

    test('Still wipes tokens and signs out even if POST /auth/logout fails offline', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = SecureTokenStorage(forceWebFallback: true);
      await storage.saveTokens(accessToken: 'acc-2', refreshToken: 'ref-2');

      final repo = AuthRepository(
        createDioClient(
          httpClientAdapter: _LogoutStubAdapter(
            (_, __) async => throw DioException(
              requestOptions: RequestOptions(path: '/auth/logout'),
              type: DioExceptionType.connectionError,
            ),
          ),
        ),
      );

      final container = ProviderContainer(
        overrides: [
          tokenStorageProvider.overrideWithValue(storage),
          authRepositoryProvider.overrideWithValue(repo),
        ],
      );
      addTearDown(container.dispose);

      await container.read(sessionControllerProvider.notifier).setSignedIn(
            user: sampleUser,
            accessToken: 'acc-2',
            refreshToken: 'ref-2',
          );

      await container.read(logoutControllerProvider.notifier).logout();

      expect(await storage.readTokenPair(), isNull);
      expect(container.read(sessionControllerProvider).status, AuthStatus.signedOut);
    });
  });
}
