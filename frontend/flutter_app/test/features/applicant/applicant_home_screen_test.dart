import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:raahai/core/network/dio_client.dart';
import 'package:raahai/core/storage/token_storage.dart';
import 'package:raahai/core/theme/app_theme.dart';
import 'package:raahai/core/widgets/case_card.dart';
import 'package:raahai/core/widgets/empty_state.dart';
import 'package:raahai/features/applicant/data/applicant_repository.dart';
import 'package:raahai/features/applicant/presentation/applicant_home_screen.dart';
import 'package:raahai/features/auth/application/session_controller.dart';
import 'package:raahai/features/auth/data/models/user_model.dart';
import 'package:raahai/features/notifications/data/notifications_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _HomeStubAdapter implements HttpClientAdapter {
  _HomeStubAdapter(this.onFetch);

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
    fullName: 'Ahmed Raza',
    role: UserRole.applicant,
    isActive: true,
  );

  NotificationsRepository emptyNotifRepo() => NotificationsRepository(
        createDioClient(
          httpClientAdapter: _HomeStubAdapter(
            (_) async => _json(200, {
              'unread_count': 0,
              'pagination': {
                'page': 1,
                'limit': 20,
                'total_records': 0,
                'total_pages': 0,
                'has_next': false,
                'has_prev': false,
              },
              'data': <dynamic>[],
            }),
          ),
        ),
      );

  group('ApplicantHomeScreen Tests (T4.2)', () {
    testWidgets('Renders friendly EmptyState when applicant has zero cases', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final storage = SecureTokenStorage(forceWebFallback: true);
      final repo = ApplicantRepository(
        createDioClient(
          httpClientAdapter: _HomeStubAdapter(
            (_) async => _json(200, {
              'pagination': {
                'page': 1,
                'limit': 50,
                'total_records': 0,
                'total_pages': 0,
                'has_next': false,
                'has_prev': false,
              },
              'data': <dynamic>[],
            }),
          ),
        ),
      );

      final container = ProviderContainer(
        overrides: [
          tokenStorageProvider.overrideWithValue(storage),
          applicantRepositoryProvider.overrideWithValue(repo),
          notificationsRepositoryProvider.overrideWithValue(emptyNotifRepo()),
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
            home: const MediaQuery(
              data: MediaQueryData(size: Size(360, 800)),
              child: ApplicantHomeScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Ahmed Raza'), findsOneWidget);
      expect(find.text('Need help? Apply now'), findsOneWidget);
      expect(find.byType(EmptyState), findsOneWidget);
    });

    testWidgets('Renders active case, stat row, and up to 3 recent cases with many cases', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final storage = SecureTokenStorage(forceWebFallback: true);
      final repo = ApplicantRepository(
        createDioClient(
          httpClientAdapter: _HomeStubAdapter(
            (_) async => _json(200, {
              'pagination': {
                'page': 1,
                'limit': 50,
                'total_records': 4,
                'total_pages': 1,
                'has_next': false,
                'has_prev': false,
              },
              'data': [
                for (var i = 1; i <= 4; i++)
                  {
                    'id': 'id-$i',
                    'ticket_id': 'RAAH-2026-00$i',
                    'submission_source': 'USER_APP',
                    'workflow_status': i == 1
                        ? 'OBJECTION_RAISED'
                        : (i == 4 ? 'COMPLETED' : 'PENDING_REVIEW'),
                    'location_normalized': 'Karachi Sector $i',
                    'crisis_type': 'food',
                    'family_size': 4,
                    'income_monthly': 0,
                    'objection_reasons': <String>[],
                    'resubmission_count': 0,
                    'created_at': '2026-12-03T01:00:00',
                    'updated_at': '2026-12-03T01:00:00',
                  },
              ],
            }),
          ),
        ),
      );

      final container = ProviderContainer(
        overrides: [
          tokenStorageProvider.overrideWithValue(storage),
          applicantRepositoryProvider.overrideWithValue(repo),
          notificationsRepositoryProvider.overrideWithValue(emptyNotifRepo()),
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
            home: const MediaQuery(
              data: MediaQueryData(size: Size(360, 800)),
              child: ApplicantHomeScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Active Case'), findsOneWidget);
      expect(find.text('Recent Cases'), findsOneWidget);
      expect(find.byType(CaseCard), findsNWidgets(3));
    });
  });
}
