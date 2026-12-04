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
import 'package:raahai/features/auth/presentation/register_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RegisterStubAdapter implements HttpClientAdapter {
  _RegisterStubAdapter(this.onFetch);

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

  group('RegisterScreen Tests (T2.7)', () {
    testWidgets('Shows NGO staff/volunteer notice and requires email or phone', (tester) async {
      SharedPreferences.setMockInitialValues({});
        tester.view.physicalSize = const Size(900, 1800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
      final storage = SecureTokenStorage(forceWebFallback: true);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [tokenStorageProvider.overrideWithValue(storage)],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const RegisterScreen(),
          ),
        ),
      );

      expect(
        find.textContaining('Volunteer and NGO staff accounts are created by the organization'),
        findsOneWidget,
      );

      await tester.enterText(find.byType(TextFormField).at(0), 'Ayesha');
      await tester.enterText(find.byType(TextFormField).at(3), 'Secret@123');
      await tester.pump();
      expect(find.text('Strong'), findsOneWidget);

      await tester.tap(find.text('Create account'));
      await tester.pump();
      expect(
        find.text('Please provide at least an email address or a phone number.'),
        findsOneWidget,
      );
    });

    testWidgets('Successful applicant registration signs in and redirects to /applicant/home', (tester) async {
      SharedPreferences.setMockInitialValues({});
        tester.view.physicalSize = const Size(900, 1800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
      final storage = SecureTokenStorage(forceWebFallback: true);
      final repo = AuthRepository(
        createDioClient(
          httpClientAdapter: _RegisterStubAdapter(
            (_, body) async => _json(201, {
              'access_token': 'new-acc-1',
              'refresh_token': 'new-ref-1',
              'token_type': 'bearer',
              'expires_in_minutes': 60,
              'user': {
                'id': 'u-new',
                'full_name': body?['full_name'] ?? 'Ayesha',
                'phone': body?['phone'],
                'role': 'APPLICANT',
                'city': body?['city'],
                'is_active': true,
              },
            }),
          ),
        ),
      );

      final router = createAppRouter(initialLocation: AppRoutes.register);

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

      await tester.enterText(find.byType(TextFormField).at(0), 'Ayesha Siddiqui');
      await tester.enterText(find.byType(TextFormField).at(1), '+923009998877');
      await tester.enterText(find.byType(TextFormField).at(3), 'Secret@123');
      await tester.enterText(find.byType(TextFormField).at(4), 'Karachi');
      await tester.tap(find.text('Create account'));
      await tester.pumpAndSettle();

      expect(router.routeInformationProvider.value.uri.path, AppRoutes.applicantHome);
      final pair = await storage.readTokenPair();
      expect(pair?.accessToken, 'new-acc-1');
    });
  });
}
