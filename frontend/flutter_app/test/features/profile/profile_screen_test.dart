import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:raahai/core/config/app_config.dart';
import 'package:raahai/core/network/dio_client.dart';
import 'package:raahai/core/storage/token_storage.dart';
import 'package:raahai/core/theme/app_theme.dart';
import 'package:raahai/features/auth/application/session_controller.dart';
import 'package:raahai/features/auth/data/auth_repository.dart';
import 'package:raahai/features/auth/data/models/user_model.dart';
import 'package:raahai/features/profile/presentation/profile_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ProfileStubAdapter implements HttpClientAdapter {
  _ProfileStubAdapter(this.onFetch);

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

  group('ProfileScreen Tests (T2.10)', () {
    for (final role in UserRole.values) {
      testWidgets('Displays correct role badge for ${role.toApi()}', (tester) async {
      tester.view.physicalSize = const Size(900, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
        SharedPreferences.setMockInitialValues({});
        final storage = SecureTokenStorage(forceWebFallback: true);
        final controller = SessionController(storage);
        final user = User(
          id: 'u-${role.name}',
          fullName: 'Test ${role.displayName}',
          email: '${role.name}@raahai.org',
          phone: '+923001112233',
          role: role,
          city: 'Lahore',
          isActive: true,
        );
        await controller.setSignedIn(
          user: user,
          accessToken: 'acc',
          refreshToken: 'ref',
        );

        final repo = AuthRepository(
          createDioClient(
            httpClientAdapter: _ProfileStubAdapter(
              (_, __) async => _json(200, user.toJson()),
            ),
          ),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              tokenStorageProvider.overrideWithValue(storage),
              sessionControllerProvider.overrideWith((_) => controller),
              authRepositoryProvider.overrideWithValue(repo),
            ],
            child: MaterialApp(
              theme: AppTheme.light,
              home: const ProfileScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text(role.displayName.toUpperCase()), findsOneWidget);
        expect(find.text('RaahAI v${AppConfig.appVersion}'), findsOneWidget);
      });
    }

    testWidgets('Saves edits via PATCH /users/me and updates SessionController', (tester) async {
      tester.view.physicalSize = const Size(900, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final storage = SecureTokenStorage(forceWebFallback: true);
      final controller = SessionController(storage);
      const user = User(
        id: 'u-1',
        fullName: 'Ahmed Raza',
        email: 'ahmed@example.com',
        phone: '+923001112233',
        role: UserRole.applicant,
        city: 'Karachi',
        isActive: true,
      );
      await controller.setSignedIn(
        user: user,
        accessToken: 'acc',
        refreshToken: 'ref',
      );

      final repo = AuthRepository(
        createDioClient(
          httpClientAdapter: _ProfileStubAdapter((options, body) async {
            if (options.method == 'PATCH' &&
                options.uri.path.endsWith('/users/me')) {
              return _json(200, {
                ...user.toJson(),
                'full_name': body?['full_name'] ?? user.fullName,
                'city': body?['city'] ?? user.city,
              });
            }
            return _json(200, user.toJson());
          }),
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            tokenStorageProvider.overrideWithValue(storage),
            sessionControllerProvider.overrideWith((_) => controller),
            authRepositoryProvider.overrideWithValue(repo),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const ProfileScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).at(0), 'Ahmed Raza Updated');
      await tester.enterText(find.byType(TextFormField).at(1), 'Islamabad');
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();

      expect(controller.state.user?.fullName, 'Ahmed Raza Updated');
      expect(controller.state.user?.city, 'Islamabad');
      expect(find.text('Profile updated successfully.'), findsOneWidget);
    });
  });
}
