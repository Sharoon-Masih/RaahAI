import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:raahai/core/network/dio_client.dart';
import 'package:raahai/features/applicant/data/applicant_repository.dart';
import 'package:raahai/features/applicant/data/models/application_enums.dart';
import 'package:raahai/features/applicant/data/models/application_models.dart';

class _ApplicantStubAdapter implements HttpClientAdapter {
  _ApplicantStubAdapter(this.onFetch);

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
  const submitSample = <String, dynamic>{
    'success': true,
    'message': 'Application submitted and queued for AI processing.',
    'application_id': '85f93c22-d846-4edb-b3e1-54727571741c',
    'ticket_id': 'RAAH-20261202-3AC600',
    'workflow_status': 'SUBMITTED',
    'is_duplicate': false,
  };

  const myListSample = <String, dynamic>{
    'pagination': {
      'page': 1,
      'limit': 20,
      'total_records': 1,
      'total_pages': 1,
      'has_next': false,
      'has_prev': false,
    },
    'data': [
      {
        'id': '85f93c22-d846-4edb-b3e1-54727571741c',
        'ticket_id': 'RAAH-20261202-3AC600',
        'submission_source': 'USER_APP',
        'workflow_status': 'AI_PROCESSING',
        'applicant_name': 'Fatima Zahra',
        'phone': '+923009988771',
        'location_normalized': 'Sector 4, North Karachi',
        'crisis_type': 'food',
        'family_size': 5,
        'income_monthly': 0,
        'objection_source': null,
        'objection_reasons': <String>[],
        'resubmission_count': 0,
        'severity_score': null,
        'severity_level': null,
        'time_sensitivity': null,
        'assigned_volunteer_name': null,
        'created_at': '2026-12-02T17:55:36.846875',
        'updated_at': '2026-12-02T17:55:36.897514',
      },
    ],
  };

  const detailSample = <String, dynamic>{
    'id': '85f93c22-d846-4edb-b3e1-54727571741c',
    'ticket_id': 'RAAH-20261202-3AC600',
    'submission_source': 'USER_APP',
    'workflow_status': 'OBJECTION_RAISED',
    'applicant_name': 'Fatima Zahra',
    'phone': '+923009988771',
    'location_normalized': 'Sector 4, North Karachi',
    'crisis_type': 'food',
    'family_size': 5,
    'income_monthly': 0,
    'objection_source': 'AI',
    'objection_reasons': ['Please confirm exact house number.'],
    'resubmission_count': 1,
    'severity_score': 7.0,
    'severity_level': 'HIGH',
    'time_sensitivity': 'TODAY',
    'assigned_volunteer_name': null,
    'created_at': '2026-12-02T17:55:36.846875',
    'updated_at': '2026-12-02T17:55:36.897514',
    'applicant_user_id': 'e4f1d0e9-09d2-4b5b-b581-85e2b16cf41e',
    'submitted_by_user_id': 'e4f1d0e9-09d2-4b5b-b581-85e2b16cf41e',
    'raw_input': 'Food ration needed',
    'location_raw': 'Sector 4, North Karachi',
    'has_children': true,
    'medical_emergency': false,
    'language_detected': 'urdu',
    'description_original': 'راشن درکار ہے',
    'description_en': 'Food ration needed',
    'ai_assessment': {
      'id': '263f5d7e-aa42-46c1-889d-c730b5ede56f',
      'pipeline_status': 'COMPLETED',
      'pipeline_stage': 'completed',
      'severity_score': 7.0,
      'severity_level': 'HIGH',
    },
    'active_dispatch': {
      'id': 'disp-1',
      'status': 'ASSIGNED',
      'volunteer_instruction': 'Deliver 1 ration bag',
      'volunteer': {
        'full_name': 'Tariq Mahmood',
        'phone': '+923211000001',
      },
    },
    'status_logs': [
      {
        'id': 'log-1',
        'from_status': null,
        'to_status': 'SUBMITTED',
        'note': 'Submitted via USER_APP',
        'created_at': '2026-12-02T17:55:36.857716',
      },
    ],
  };

  group('Applicant Models & Repository Tests (T4.1)', () {
    test('Parses submit, list, and detail payloads from API samples', () {
      final sub = SubmitApplicationResult.fromJson(submitSample);
      expect(sub.applicationId, '85f93c22-d846-4edb-b3e1-54727571741c');
      expect(sub.ticketId, 'RAAH-20261202-3AC600');
      expect(sub.workflowStatus, WorkflowStatus.submitted);

      final list = ApplicationListPage.fromJson(myListSample);
      expect(list.items.length, 1);
      expect(list.items.first.crisisType, CrisisType.food);
      expect(list.items.first.submissionSource, SubmissionSource.userApp);
      expect(list.items.first.workflowStatus, WorkflowStatus.aiProcessing);

      final detail = ApplicationDetail.fromJson(detailSample);
      expect(detail.objectionSource, ObjectionSource.ai);
      expect(detail.objectionReasons, ['Please confirm exact house number.']);
      expect(detail.resubmissionCount, 1);
      expect(detail.statusLogs.length, 1);
      expect(detail.activeDispatch?.volunteerName, 'Tariq Mahmood');
      expect(detail.activeDispatch?.volunteerPhone, '+923211000001');
      expect(detail.aiSummary?.severityLevel, 'HIGH');
    });

    test('Repository sends correct methods, paths, and query parameters', () async {
      final calls = <String>[];
      final repo = ApplicantRepository(
        createDioClient(
          httpClientAdapter: _ApplicantStubAdapter((options, _) async {
            calls.add('${options.method} ${options.uri.path}');
            if (options.method == 'POST' &&
                options.uri.path.endsWith('/public/applications')) {
              return _json(201, submitSample);
            }
            if (options.method == 'POST' &&
                options.uri.path.endsWith('/applications')) {
              return _json(201, submitSample);
            }
            if (options.method == 'GET' &&
                options.uri.path.endsWith('/applications/my')) {
              expect(options.queryParameters['workflow_status'], 'OBJECTION_RAISED');
              expect(options.queryParameters['crisis_type'], 'food');
              return _json(200, myListSample);
            }
            if (options.method == 'GET' &&
                options.uri.path.endsWith('/applications/app-1')) {
              return _json(200, detailSample);
            }
            if (options.method == 'PATCH' &&
                options.uri.path.endsWith('/applications/app-1/resubmit')) {
              return _json(200, {
                ...submitSample,
                'workflow_status': 'AI_PROCESSING',
              });
            }
            return _json(404, {'detail': 'Not found'});
          }),
        ),
      );

      await repo.submitApplication(
        const SubmitApplicationInput(rawInput: 'Urgent food ration needed'),
      );
      await repo.submitPublicApplication(
        const SubmitApplicationInput(
          phone: '03001234567',
          locationText: 'Karachi',
          crisisType: CrisisType.shelter,
          rawInput: 'Urgent shelter support needed.',
        ),
      );
      expect(CrisisType.fromApi('shelter'), CrisisType.shelter);
      expect(CrisisType.fromApi('other'), CrisisType.other);
      await repo.listMyApplications(
        workflowStatus: WorkflowStatus.objectionRaised,
        crisisType: CrisisType.food,
      );
      await repo.getApplicationDetail('app-1');
      final res = await repo.resubmitApplication(
        'app-1',
        const ResubmitApplicationInput(
          clarificationNote: 'Added street 5 house 12',
        ),
      );
      expect(res.workflowStatus, WorkflowStatus.aiProcessing);
      expect(calls, [
        'POST /api/v1/applications',
        'POST /api/v1/public/applications',
        'GET /api/v1/applications/my',
        'GET /api/v1/applications/app-1',
        'PATCH /api/v1/applications/app-1/resubmit',
      ]);
    });
  });
}
