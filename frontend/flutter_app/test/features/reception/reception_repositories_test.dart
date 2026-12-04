import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:raahai/features/applicant/data/models/application_enums.dart';
import 'package:raahai/features/applicant/data/models/application_models.dart';
import 'package:raahai/features/reception/data/dashboard_repository.dart';
import 'package:raahai/features/reception/data/models/dashboard_models.dart';
import 'package:raahai/features/reception/data/models/reception_models.dart';
import 'package:raahai/features/reception/data/models/volunteer_models.dart';
import 'package:raahai/features/reception/data/reception_repository.dart';
import 'package:raahai/features/reception/data/volunteers_repository.dart';

class _CapturedRequest {
  _CapturedRequest(this.options);

  final RequestOptions options;
}

class _StubAdapter implements HttpClientAdapter {
  _StubAdapter(this.handler);

  final ResponseBody Function(RequestOptions options) handler;
  final List<_CapturedRequest> requests = [];

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(_CapturedRequest(options));
    return handler(options);
  }
}

Map<String, dynamic> _loadSample(String filename) {
  final file = File('../../docs/api_samples/$filename');
  final raw = file.existsSync()
      ? file.readAsStringSync()
      : File('docs/api_samples/$filename').readAsStringSync();
  return jsonDecode(raw) as Map<String, dynamic>;
}

ResponseBody _jsonResponse(Map<String, dynamic> body, [int statusCode = 200]) {
  return ResponseBody.fromString(
    jsonEncode(body),
    statusCode,
    headers: {
      Headers.contentTypeHeader: ['application/json'],
    },
  );
}

void main() {
  group('Saved API sample parsing', () {
    test('parses dashboard_summary.json', () {
      final json = _loadSample('dashboard_summary.json');
      final summary = DashboardSummary.fromJson(json);

      expect(summary.totalApplications, greaterThanOrEqualTo(0));
      expect(summary.severityBreakdown.raw, isNotEmpty);
      expect(summary.volunteerMetrics.total, greaterThanOrEqualTo(0));
    });

    test('parses reception_applications_queue.json', () {
      final json = _loadSample('reception_applications_queue.json');
      final page = ApplicationListPage.fromJson(json);

      expect(page.pagination.page, 1);
      expect(page.items, isNotEmpty);
      final firstRow = (json['data'] as List).first as Map<String, dynamic>;
      expect(page.items.first.ticketId, firstRow['ticket_id']);
      expect(page.items.first.workflowStatus, isA<WorkflowStatus>());
    });

    test('parses reception_application_detail.json with AI and traces', () {
      final json = _loadSample('reception_application_detail.json');
      final detail = ReceptionCaseDetail.fromJson(json);

      expect(detail.summary.id, isNotEmpty);
      expect(detail.rawInput, isNotEmpty);
      expect(detail.statusLogs, isNotEmpty);
      if (detail.aiAssessment != null) {
        expect(detail.aiAssessment!.pipelineStatus, isNotEmpty);
      }
      if (detail.agentTraces.isNotEmpty) {
        expect(detail.agentTraces.first.agentName, isNotEmpty);
      }
    });

    test('parses volunteers_list.json and volunteer_detail.json', () {
      final listJson = _loadSample('volunteers_list.json');
      final listPage = VolunteerListPage.fromJson(listJson);
      expect(listPage.data, isNotEmpty);

      final detailJson = _loadSample('volunteer_detail.json');
      final vol = Volunteer.fromJson(detailJson);
      expect(vol.id, isNotEmpty);
      expect(vol.fullName, isNotEmpty);
    });
  });

  group('Reception, Volunteers, and Dashboard repositories', () {
    test('ReceptionRepository calls all 11 endpoints with expected payloads',
        () async {
      final queueSample = _loadSample('reception_applications_queue.json');
      final detailSample = _loadSample('reception_application_detail.json');
      final walkInSample = _loadSample('reception_walkin_submit.json');

      final adapter = _StubAdapter((options) {
        if (options.path == '/reception/applications' &&
            options.method == 'GET') {
          return _jsonResponse(queueSample);
        }
        if (options.path == '/reception/applications' &&
            options.method == 'POST') {
          return _jsonResponse(walkInSample, 201);
        }
        if (options.path.endsWith('/resubmit') && options.method == 'PATCH') {
          return _jsonResponse(walkInSample);
        }
        if (options.path.endsWith('/requeue-ai') && options.method == 'POST') {
          return _jsonResponse({'success': true, 'message': 'Requeued'});
        }
        return _jsonResponse(detailSample);
      });

      final dio = Dio()..httpClientAdapter = adapter;
      final repo = ReceptionRepository(dio);

      final queue = await repo.listQueue(
        filter: const ReceptionQueueFilter(
          workflowStatus: 'READY_FOR_REVIEW',
          sortBy: 'severity',
        ),
      );
      expect(queue.items, isNotEmpty);

      final walkIn = await repo.createWalkIn(
        const SubmitApplicationInput(
          applicantName: 'Walk-in Applicant',
          phone: '03001234567',
          locationText: 'Lyari, Karachi',
          crisisType: CrisisType.food,
          familySize: 4,
          incomeMonthly: 0,
          description: 'Urgent food ration needed.',
        ),
      );
      expect(
        walkIn.ticketId,
        _loadSample('reception_walkin_submit.json')['ticket_id'],
      );

      const appId = 'case-123';
      await repo.getDetail(appId);
      await repo.resubmitWalkIn(
        appId,
        const ResubmitApplicationInput(clarificationNote: 'Updated address'),
      );
      await repo.approve(
        appId,
        input: const ApproveApplicationInput(
          adminNotes: 'Verified',
          volunteerId: 'vol-1',
        ),
      );
      await repo.assignVolunteer(
        appId,
        const AssignVolunteerInput(
          volunteerId: 'vol-2',
          volunteerInstruction: 'Deliver ration pack',
        ),
      );
      await repo.raiseObjection(
        appId,
        const RaiseObjectionInput(reasons: ['Missing landmark']),
      );
      await repo.reject(
        appId,
        const RejectApplicationInput(reason: 'Duplicate request'),
      );
      await repo.complete(
        appId,
        input: const CompleteApplicationInput(completionNote: 'Delivered'),
      );
      await repo.reopenTask(
        appId,
        const ReopenTaskInput(reason: 'Photo unclear'),
      );
      final requeue = await repo.requeueAi(appId);
      expect(requeue['success'], isTrue);

      expect(adapter.requests.length, 11);
      expect(
        adapter.requests.first.options.queryParameters['sort_by'],
        'severity',
      );
    });

    test('VolunteersRepository and DashboardRepository call expected endpoints',
        () async {
      final listSample = _loadSample('volunteers_list.json');
      final detailSample = _loadSample('volunteer_detail.json');
      final summarySample = _loadSample('dashboard_summary.json');

      final adapter = _StubAdapter((options) {
        if (options.path == '/volunteers' && options.method == 'GET') {
          return _jsonResponse(listSample);
        }
        if (options.path == '/dashboard/summary') {
          return _jsonResponse(summarySample);
        }
        if (options.method == 'DELETE') {
          return _jsonResponse({'success': true});
        }
        return _jsonResponse(detailSample);
      });

      final dio = Dio()..httpClientAdapter = adapter;
      final volRepo = VolunteersRepository(dio);
      final dashRepo = DashboardRepository(dio);

      await volRepo.createVolunteer(
        const CreateVolunteerInput(
          fullName: 'Bilal Ahmed',
          phone: '03001112233',
          city: 'Karachi',
          skills: ['food', 'medical'],
        ),
      );
      final list = await volRepo.listVolunteers(city: 'Karachi', available: true);
      expect(list.data, isNotEmpty);

      await volRepo.getVolunteer('vol-1');
      await volRepo.createVolunteerAccount(
        'vol-1',
        const CreateVolunteerAccountInput(password: 'secret123'),
      );
      await volRepo.updateVolunteer(
        'vol-1',
        const UpdateVolunteerInput(isAvailable: false),
      );
      await volRepo.deleteVolunteer('vol-1');

      final summary = await dashRepo.getSummary();
      expect(summary.totalApplications, greaterThanOrEqualTo(0));
      expect(adapter.requests.length, 7);
    });

    test('ReceptionRepository.bulkUpload sends multipart CSV to /reception/bulk-upload',
        () async {
      final adapter = _StubAdapter((options) {
        expect(options.method, 'POST');
        expect(options.path, '/reception/bulk-upload');
        return _jsonResponse({
          'total_rows': 1,
          'imported_count': 1,
          'failed_count': 0,
          'created_tickets': [
            {
              'row': 2,
              'application_id': 'app-bulk-1',
              'ticket_id': 'RAAH-20261204-001',
              'applicant_name': 'Fatima Bibi',
            },
          ],
          'errors': <dynamic>[],
        });
      });

      final repo = ReceptionRepository(Dio()..httpClientAdapter = adapter);
      final result = await repo.bulkUpload(
        bytes: Uint8List.fromList(utf8.encode('phone,location,description\n03001112233,Karachi,Food aid')),
        filename: 'import.csv',
      );

      expect(result.totalRows, 1);
      expect(result.importedCount, 1);
      expect(result.createdTickets.first.ticketId, 'RAAH-20261204-001');
    });
  });
}
