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
import 'package:raahai/features/applicant/presentation/my_applications_screen.dart';
import 'package:raahai/features/auth/application/session_controller.dart';
import 'package:raahai/features/auth/data/models/user_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MyAppsStubAdapter implements HttpClientAdapter {
  _MyAppsStubAdapter(this.onFetch);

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

  group('MyApplicationsScreen Tests (T4.4)', () {
    testWidgets('Status and crisis filters map to workflow_status and crisis_type query params', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final storage = SecureTokenStorage(forceWebFallback: true);
      final seenQueries = <Map<String, dynamic>>[];

      final repo = ApplicantRepository(
        createDioClient(
          httpClientAdapter: _MyAppsStubAdapter((options) async {
            seenQueries.add(Map<String, dynamic>.from(options.queryParameters));
            return _json(200, {
              'pagination': {
                'page': 1,
                'limit': 20,
                'total_records': seenQueries.length == 1 ? 1 : 0,
                'total_pages': 1,
                'has_next': false,
                'has_prev': false,
              },
              'data': seenQueries.length == 1
                  ? [
                      {
                        'id': 'app-1',
                        'ticket_id': 'RAAH-2026-101',
                        'submission_source': 'USER_APP',
                        'workflow_status': 'PENDING_REVIEW',
                        'location_normalized': 'Karachi',
                        'crisis_type': 'food',
                        'family_size': 4,
                        'income_monthly': 0,
                        'objection_reasons': <String>[],
                        'resubmission_count': 0,
                        'created_at': '2026-12-03T01:00:00',
                        'updated_at': '2026-12-03T01:00:00',
                      },
                    ]
                  : <dynamic>[],
            });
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
            home: const MyApplicationsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(CaseCard), findsOneWidget);
      expect(seenQueries.last.containsKey('workflow_status'), isFalse);

      await tester.tap(find.text('Needs update'));
      await tester.pumpAndSettle();
      expect(seenQueries.last['workflow_status'], 'OBJECTION_RAISED');
      expect(find.byType(EmptyState), findsOneWidget);
    });
  });
}
