import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:raahai/core/network/dio_client.dart';
import 'package:raahai/core/storage/token_storage.dart';
import 'package:raahai/core/theme/app_theme.dart';
import 'package:raahai/core/widgets/phone_link.dart';
import 'package:raahai/features/applicant/application/case_detail_controller.dart';
import 'package:raahai/features/applicant/data/applicant_repository.dart';
import 'package:raahai/features/applicant/data/models/application_enums.dart';
import 'package:raahai/features/applicant/presentation/applicant_case_detail_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _DetailStubAdapter implements HttpClientAdapter {
  _DetailStubAdapter(this.onFetch);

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

  Map<String, dynamic> makeDetail({
    required String status,
    String? objectionSource,
    List<String> reasons = const [],
    String? volunteerName,
    String? volunteerPhone,
  }) =>
      {
        'id': 'app-1',
        'ticket_id': 'RAAH-2026-500',
        'submission_source': 'USER_APP',
        'workflow_status': status,
        'location_normalized': 'Sector 4, North Karachi',
        'crisis_type': 'food',
        'family_size': 5,
        'income_monthly': 0,
        'objection_source': objectionSource,
        'objection_reasons': reasons,
        'resubmission_count': 0,
        'assigned_volunteer_name': volunteerName,
        'created_at': '2026-12-03T01:00:00',
        'updated_at': '2026-12-03T01:05:00',
        'submitted_by_user_id': 'u-1',
        'raw_input': 'Food ration needed',
        'description_original': 'Rashan khatam hai',
        'description_en': 'Food ration needed',
        'active_dispatch': volunteerName != null
            ? {
                'id': 'disp-1',
                'status': 'ASSIGNED',
                'volunteer': {
                  'full_name': volunteerName,
                  'phone': volunteerPhone,
                },
              }
            : null,
        'status_logs': [
          {
            'id': 'log-1',
            'from_status': null,
            'to_status': 'SUBMITTED',
            'note': 'Submitted via USER_APP',
            'created_at': '2026-12-03T01:00:00',
          },
          {
            'id': 'log-2',
            'from_status': 'SUBMITTED',
            'to_status': status,
            'note': 'Updated',
            'created_at': '2026-12-03T01:01:00',
          },
        ],
      };

  group('ApplicantCaseDetailScreen & Polling Tests (T4.5)', () {
    test('Polls while AI_PROCESSING and stops once status reaches PENDING_REVIEW', () async {
      var calls = 0;
      final repo = ApplicantRepository(
        createDioClient(
          httpClientAdapter: _DetailStubAdapter((_) async {
            calls++;
            return _json(
              200,
              makeDetail(
                status: calls == 1 ? 'AI_PROCESSING' : 'PENDING_REVIEW',
              ),
            );
          }),
        ),
      );

      final controller = ApplicantCaseDetailController(
        repo,
        'app-1',
        pollInterval: const Duration(milliseconds: 50),
      );
      addTearDown(controller.dispose);

      await controller.load();
      expect(controller.state.detail?.workflowStatus, WorkflowStatus.aiProcessing);
      expect(controller.isPolling, isTrue);

      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(controller.state.detail?.workflowStatus, WorkflowStatus.pendingReview);
      expect(controller.isPolling, isFalse);
    });

    testWidgets('Displays OBJECTION_RAISED banner and assigned volunteer PhoneLink', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final storage = SecureTokenStorage(forceWebFallback: true);
      final repo = ApplicantRepository(
        createDioClient(
          httpClientAdapter: _DetailStubAdapter(
            (_) async => _json(
              200,
              makeDetail(
                status: 'OBJECTION_RAISED',
                objectionSource: 'AI',
                reasons: ['Please confirm exact street number.'],
                volunteerName: 'Tariq Mahmood',
                volunteerPhone: '+923211000001',
              ),
            ),
          ),
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            tokenStorageProvider.overrideWithValue(storage),
            applicantRepositoryProvider.overrideWithValue(repo),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const ApplicantCaseDetailScreen(applicationId: 'app-1'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Raised by our AI review'), findsOneWidget);
      expect(find.text('Please confirm exact street number.'), findsOneWidget);
      expect(find.text('Update my application'), findsOneWidget);
      expect(find.text('Tariq Mahmood'), findsOneWidget);
      expect(find.byType(PhoneLink), findsOneWidget);
    });
  });
}
