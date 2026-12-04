import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:raahai/core/network/dio_client.dart';
import 'package:raahai/core/storage/token_storage.dart';
import 'package:raahai/core/theme/app_theme.dart';
import 'package:raahai/features/applicant/data/applicant_repository.dart';
import 'package:raahai/features/applicant/presentation/applicant_apply_screen.dart';
import 'package:raahai/features/applicant/presentation/applicant_case_detail_screen.dart';
import 'package:raahai/features/auth/application/session_controller.dart';
import 'package:raahai/features/auth/data/models/user_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _EdgeStubAdapter implements HttpClientAdapter {
  _EdgeStubAdapter(this.onFetch);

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

  const applicant = User(
    id: 'u-1',
    fullName: 'Fatima Zahra',
    role: UserRole.applicant,
    isActive: true,
  );

  group('Applicant Edge Cases Tests (T4.7)', () {
    testWidgets('Handles 409 duplicate submission with friendly message', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final storage = SecureTokenStorage(forceWebFallback: true);
      final repo = ApplicantRepository(
        createDioClient(
          httpClientAdapter: _EdgeStubAdapter(
            (_) async => _json(409, {
              'success': false,
              'error': 'CONFLICT',
              'detail': 'Duplicate application detected.',
            }),
          ),
        ),
      );

      final container = ProviderContainer(
        overrides: [
          tokenStorageProvider.overrideWithValue(storage),
          applicantRepositoryProvider.overrideWithValue(repo),
        ],
      );
      addTearDown(container.dispose);

      await container.read(sessionControllerProvider.notifier).setSignedIn(
            user: applicant,
            accessToken: 'acc',
            refreshToken: 'ref',
          );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.light,
            home: const ApplicantApplyScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byType(TextFormField).first,
        'Duplicate help request for food ration in Karachi.',
      );
      await tester.tap(find.text('Submit application'));
      await tester.pumpAndSettle();

      expect(find.text('Duplicate application detected.'), findsWidgets);
    });

    testWidgets('Handles offline submission without losing form text', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final storage = SecureTokenStorage(forceWebFallback: true);
      final repo = ApplicantRepository(
        createDioClient(
          httpClientAdapter: _EdgeStubAdapter(
            (_) async => throw DioException(
              requestOptions: RequestOptions(path: '/applications'),
              type: DioExceptionType.connectionError,
            ),
          ),
        ),
      );

      final container = ProviderContainer(
        overrides: [
          tokenStorageProvider.overrideWithValue(storage),
          applicantRepositoryProvider.overrideWithValue(repo),
        ],
      );
      addTearDown(container.dispose);

      await container.read(sessionControllerProvider.notifier).setSignedIn(
            user: applicant,
            accessToken: 'acc',
            refreshToken: 'ref',
          );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.light,
            home: const ApplicantApplyScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      const input = 'Offline test request with enough characters.';
      await tester.enterText(find.byType(TextFormField).first, input);
      await tester.tap(find.text('Submit application'));
      await tester.pumpAndSettle();

      expect(find.textContaining('You appear to be offline'), findsWidgets);
      expect(find.text(input), findsOneWidget);
    });

    testWidgets('Rejects very long text (> 10,000 chars) inline before API call', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final storage = SecureTokenStorage(forceWebFallback: true);
      var apiCalled = false;
      final repo = ApplicantRepository(
        createDioClient(
          httpClientAdapter: _EdgeStubAdapter((_) async {
            apiCalled = true;
            return _json(201, {});
          }),
        ),
      );

      final container = ProviderContainer(
        overrides: [
          tokenStorageProvider.overrideWithValue(storage),
          applicantRepositoryProvider.overrideWithValue(repo),
        ],
      );
      addTearDown(container.dispose);

      await container.read(sessionControllerProvider.notifier).setSignedIn(
            user: applicant,
            accessToken: 'acc',
            refreshToken: 'ref',
          );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.light,
            home: const ApplicantApplyScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).first, 'a' * 10005);
      await tester.tap(find.text('Submit application'));
      await tester.pumpAndSettle();

      expect(apiCalled, isFalse);
      expect(
        find.text('Text is too long (maximum 10,000 characters).'),
        findsOneWidget,
      );
    });

    testWidgets('Shows friendly 403/404 screen when opening another user case', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final storage = SecureTokenStorage(forceWebFallback: true);
      final repo403 = ApplicantRepository(
        createDioClient(
          httpClientAdapter: _EdgeStubAdapter(
            (_) async => _json(403, {
              'success': false,
              'error': 'FORBIDDEN',
              'detail': 'Not allowed',
            }),
          ),
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            tokenStorageProvider.overrideWithValue(storage),
            applicantRepositoryProvider.overrideWithValue(repo403),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const ApplicantCaseDetailScreen(applicationId: 'other-user-case'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Access Denied'), findsOneWidget);
      expect(find.text('Back to My Cases'), findsOneWidget);
    });
  });
}
