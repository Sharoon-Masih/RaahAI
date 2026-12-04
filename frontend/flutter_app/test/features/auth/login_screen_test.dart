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
import 'package:raahai/features/auth/data/auth_repository.dart';
import 'package:raahai/features/auth/presentation/login_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _LoginStubAdapter implements HttpClientAdapter {
  _LoginStubAdapter(this.onFetch);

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

  group('LoginScreen Tests (T2.6)', () {
    testWidgets('Renders mobile (360px) and desktop (1280px) without overflow and validates fields', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final storage = SecureTokenStorage(forceWebFallback: true);

      for (final width in [360.0, 1280.0]) {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [tokenStorageProvider.overrideWithValue(storage)],
            child: MaterialApp(
              theme: AppTheme.light,
              home: MediaQuery(
                data: MediaQueryData(size: Size(width, 800)),
                child: const LoginScreen(),
              ),
            ),
          ),
        );

        expect(find.text('Welcome back'), findsOneWidget);
        expect(find.text('Sign in'), findsOneWidget);

        await tester.tap(find.text('Sign in'));
        await tester.pump();
        expect(find.text('Please enter your email or phone number.'), findsOneWidget);
        expect(find.text('Please enter your password.'), findsOneWidget);
      }
    });

    testWidgets('Shows error banner on 401 wrong credentials', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final storage = SecureTokenStorage(forceWebFallback: true);
      final repo = AuthRepository(
        createDioClient(
          httpClientAdapter: _LoginStubAdapter(
            (_, __) async => _json(401, {
              'success': false,
              'error': 'UNAUTHORIZED',
              'detail': 'Invalid credentials.',
            }),
          ),
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            tokenStorageProvider.overrideWithValue(storage),
            authRepositoryProvider.overrideWithValue(repo),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const LoginScreen(),
          ),
        ),
      );

      await tester.enterText(
        find.byType(TextFormField).at(0),
        'wrong@raahai.org',
      );
      await tester.enterText(
        find.byType(TextFormField).at(1),
        'WrongPass',
      );
      await tester.tap(find.text('Sign in'));
      await tester.pumpAndSettle();

      expect(find.text('Invalid credentials.'), findsOneWidget);
    });

    for (final roleCase in [
      (chip: 'Admin', role: 'ADMIN', expectedHome: AppRoutes.receptionDashboard),
      (chip: 'Reception', role: 'RECEPTION', expectedHome: AppRoutes.receptionDashboard),
      (chip: 'Volunteer', role: 'VOLUNTEER', expectedHome: AppRoutes.volunteerHome),
      (chip: 'Applicant', role: 'APPLICANT', expectedHome: AppRoutes.applicantHome),
    ]) {
      testWidgets('Quick-fill ${roleCase.chip} signs in and lands on ${roleCase.expectedHome}', (tester) async {
        SharedPreferences.setMockInitialValues({});
        tester.view.physicalSize = const Size(900, 1800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final storage = SecureTokenStorage(forceWebFallback: true);
        final repo = AuthRepository(
          createDioClient(
            httpClientAdapter: _LoginStubAdapter(
              (_, __) async => _json(200, {
                'access_token': 'acc-1',
                'refresh_token': 'ref-1',
                'token_type': 'bearer',
                'expires_in_minutes': 60,
                'user': {
                  'id': 'u-1',
                  'full_name': 'Seed ${roleCase.chip}',
                  'email': 'seed@raahai.org',
                  'role': roleCase.role,
                  'is_active': true,
                },
              }),
            ),
          ),
        );

        final router = createAppRouter(initialLocation: AppRoutes.login);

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

        await tester.tap(find.text(roleCase.chip));
        await tester.pump();
        await tester.tap(find.text('Sign in'));
        // Staff dashboards run a periodic refresh timer, so pumpAndSettle would
        // never complete; pump a bounded number of frames instead.
        for (var i = 0; i < 15; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }

        expect(router.routeInformationProvider.value.uri.path, roleCase.expectedHome);
      });
    }
  });
}
