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

class _ResubmitStubAdapter implements HttpClientAdapter {
  _ResubmitStubAdapter(this.onFetch);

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
    role: UserRole.applicant,
    isActive: true,
  );

  group('ApplicantResubmitScreen Tests (T4.6)', () {
    testWidgets('Shows pinned objection reasons, resubmission count, and returns to detail on PATCH /resubmit', (tester) async {
      tester.view.physicalSize = const Size(900, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final storage = SecureTokenStorage(forceWebFallback: true);
      var resubmitted = false;
      Map<String, dynamic>? capturedPatch;

      final dio = createDioClient(
        httpClientAdapter: _ResubmitStubAdapter((options, body) async {
          if (options.uri.path.endsWith('/notifications')) {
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
          if (options.method == 'PATCH' &&
              options.uri.path.endsWith('/resubmit')) {
            resubmitted = true;
            capturedPatch = body;
            return _json(200, {
              'success': true,
              'message': 'Resubmitted',
              'application_id': 'app-1',
              'ticket_id': 'RAAH-2026-500',
              'workflow_status': 'AI_PROCESSING',
              'is_duplicate': false,
            });
          }
          return _json(200, {
            'id': 'app-1',
            'ticket_id': 'RAAH-2026-500',
            'submission_source': 'USER_APP',
            'workflow_status': resubmitted ? 'AI_PROCESSING' : 'OBJECTION_RAISED',
            'applicant_name': 'Fatima Zahra',
            'phone': '+923009988771',
            'location_normalized': 'Sector 4, North Karachi',
            'crisis_type': 'food',
            'family_size': 5,
            'income_monthly': 0,
            'objection_source': 'AI',
            'objection_reasons': ['Confirm house number'],
            'resubmission_count': 1,
            'created_at': '2026-12-03T01:00:00',
            'updated_at': '2026-12-03T01:05:00',
            'submitted_by_user_id': 'u-1',
            'raw_input': 'Food needed',
            'description_original': 'Rashan khatam hai',
            'description_en': 'Food needed',
            'status_logs': <dynamic>[],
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
                  router.go(AppRoutes.applicantCaseResubmitPath('app-1'));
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

      expect(find.text('• Confirm house number'), findsOneWidget);
      expect(find.text('Resubmissions: 1'), findsOneWidget);

      await tester.enterText(
        find.byType(TextFormField).first,
        'Added House 14 Street 3',
      );
      await tester.tap(find.text('Resubmit application'));
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(resubmitted, isTrue);
      expect(capturedPatch?['clarification_note'], 'Added House 14 Street 3');
      expect(find.byType(ApplicantCaseDetailScreen), findsOneWidget);
      expect(find.text('Being reviewed by AI'), findsOneWidget);
    });
  });
}
