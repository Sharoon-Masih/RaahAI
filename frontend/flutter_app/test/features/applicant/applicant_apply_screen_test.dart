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
import 'package:raahai/features/applicant/data/applicant_repository.dart';
import 'package:raahai/features/applicant/presentation/applicant_case_detail_screen.dart';
import 'package:raahai/features/auth/application/session_controller.dart';
import 'package:raahai/features/auth/data/models/user_model.dart';
import 'package:raahai/features/notifications/data/notifications_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ApplyStubAdapter implements HttpClientAdapter {
  _ApplyStubAdapter(this.onFetch);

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

  const applicant = User(
    id: 'u-1',
    fullName: 'Fatima Zahra',
    phone: '+923009988771',
    city: 'Karachi',
    role: UserRole.applicant,
    isActive: true,
  );

  group('ApplicantApplyScreen Tests (T4.3)', () {
    testWidgets('Free text mode submits raw_input, shows ticket confirmation, and opens case detail', (tester) async {
      tester.view.physicalSize = const Size(900, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final storage = SecureTokenStorage(forceWebFallback: true);
      Map<String, dynamic>? capturedBody;

      final dio = createDioClient(
        httpClientAdapter: _ApplyStubAdapter((options, body) async {
          if (options.method == 'POST' &&
              options.uri.path.endsWith('/applications')) {
            capturedBody = body;
            return _json(201, {
              'success': true,
              'message': 'Application submitted and queued for AI processing.',
              'application_id': 'app-created-1',
              'ticket_id': 'RAAH-20261203-001',
              'workflow_status': 'SUBMITTED',
              'is_duplicate': false,
            });
          }
          if (options.method == 'GET' &&
              options.uri.path.endsWith('/applications/app-created-1')) {
            return _json(200, {
              'id': 'app-created-1',
              'ticket_id': 'RAAH-20261203-001',
              'submission_source': 'USER_APP',
              'workflow_status': 'SUBMITTED',
              'applicant_name': 'Fatima Zahra',
              'phone': '+923009988771',
              'location_normalized': 'Karachi',
              'family_size': 1,
              'income_monthly': 0,
              'resubmission_count': 0,
              'created_at': '2026-12-03T01:00:00',
              'updated_at': '2026-12-03T01:00:00',
              'submitted_by_user_id': 'u-1',
              'raw_input': 'Mera naam Fatima hai',
              'status_logs': <dynamic>[],
            });
          }
          return _json(200, {
            'pagination': {
              'page': 1,
              'limit': 50,
              'total_records': 0,
              'total_pages': 0,
              'has_next': false,
              'has_prev': false,
            },
            'unread_count': 0,
            'data': <dynamic>[],
          });
        }),
      );
      final repo = ApplicantRepository(dio);
      final notifRepo = NotificationsRepository(dio);

      final container = ProviderContainer(
        overrides: [
          tokenStorageProvider.overrideWithValue(storage),
          applicantRepositoryProvider.overrideWithValue(repo),
          notificationsRepositoryProvider.overrideWithValue(notifRepo),
        ],
      );
      addTearDown(container.dispose);

      await container.read(sessionControllerProvider.notifier).setSignedIn(
            user: applicant,
            accessToken: 'acc',
            refreshToken: 'ref',
          );

      var navigated = false;
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: Consumer(
            builder: (context, ref, _) {
              final router = ref.watch(appRouterProvider);
              if (!navigated) {
                navigated = true;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  router.go(AppRoutes.applicantApply);
                });
              }
              return MaterialApp.router(
                theme: AppTheme.light,
                routerConfig: router,
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byType(TextFormField).first,
        'Mera naam Fatima hai, Sector 4 North Karachi, 5 afraad, rashan khatam hai.',
      );
      await tester.tap(find.text('Submit application'));
      await tester.pumpAndSettle();

      expect(capturedBody?['raw_input'], contains('Fatima'));
      expect(find.text('RAAH-20261203-001'), findsOneWidget);
      expect(find.text('Our AI is reviewing your request'), findsOneWidget);

      await tester.tap(find.text('Open case detail'));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(find.byType(ApplicantCaseDetailScreen), findsOneWidget);
    });

    testWidgets('Structured form mode walks 4 steps and submits structured fields', (tester) async {
      tester.view.physicalSize = const Size(900, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final storage = SecureTokenStorage(forceWebFallback: true);
      Map<String, dynamic>? capturedBody;

      final dio2 = createDioClient(
        httpClientAdapter: _ApplyStubAdapter((options, body) async {
          if (options.method == 'POST' &&
              options.uri.path.endsWith('/applications')) {
            capturedBody = body;
            return _json(201, {
              'success': true,
              'message': 'Submitted',
              'application_id': 'app-created-2',
              'ticket_id': 'RAAH-20261203-002',
              'workflow_status': 'SUBMITTED',
              'is_duplicate': false,
            });
          }
          return _json(200, {
            'pagination': {
              'page': 1,
              'limit': 50,
              'total_records': 0,
              'total_pages': 0,
              'has_next': false,
              'has_prev': false,
            },
            'unread_count': 0,
            'data': <dynamic>[],
          });
        }),
      );
      final repo = ApplicantRepository(dio2);
      final notifRepo2 = NotificationsRepository(dio2);

      final container = ProviderContainer(
        overrides: [
          tokenStorageProvider.overrideWithValue(storage),
          applicantRepositoryProvider.overrideWithValue(repo),
          notificationsRepositoryProvider.overrideWithValue(notifRepo2),
        ],
      );
      addTearDown(container.dispose);

      await container.read(sessionControllerProvider.notifier).setSignedIn(
            user: applicant,
            accessToken: 'acc',
            refreshToken: 'ref',
          );

      var navigated2 = false;
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: Consumer(
            builder: (context, ref, _) {
              final router = ref.watch(appRouterProvider);
              if (!navigated2) {
                navigated2 = true;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  router.go(AppRoutes.applicantApply);
                });
              }
              return MaterialApp.router(
                theme: AppTheme.light,
                routerConfig: router,
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Fill a form'));
      await tester.pumpAndSettle();

      // Step 0 -> 1 -> 2
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      // Step 2: select Medical Aid & enter description
      await tester.tap(find.text('Medical Aid'));
      await tester.pump();
      await tester.enterText(
        find.byType(TextFormField).last,
        'Urgent insulin supply required for diabetic patient.',
      );
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      // Step 3 Review -> Submit
      expect(find.text('Review your request'), findsOneWidget);
      await tester.tap(find.text('Submit application'));
      await tester.pumpAndSettle();

      expect(capturedBody?['crisis_type'], 'medical');
      expect(capturedBody?['applicant_name'], 'Fatima Zahra');
      expect(find.text('RAAH-20261203-002'), findsOneWidget);
    });
  });
}
