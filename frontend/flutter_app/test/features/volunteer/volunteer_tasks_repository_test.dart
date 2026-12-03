import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:raahai/core/network/app_exception.dart';
import 'package:raahai/features/volunteer/data/models/volunteer_task_models.dart';
import 'package:raahai/features/volunteer/data/volunteer_tasks_repository.dart';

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
  group('VolunteerTasksRepository Tests', () {
    late Dio dio;
    late _StubAdapter adapter;
    late VolunteerTasksRepository repository;

    final sampleTaskJson = <String, dynamic>{
      'dispatch_id': 'disp-001',
      'application_id': 'app-001',
      'ticket_id': 'RAAH-2026-0099',
      'dispatch_status': 'ASSIGNED',
      'workflow_status': 'ASSIGNED',
      'applicant_name': 'Fatima Begum',
      'applicant_phone': '03001234567',
      'location': 'Korangi, Karachi',
      'crisis_type': 'medical',
      'family_size': 4,
      'severity_level': 'CRITICAL',
      'severity_score': 9.2,
      'time_sensitivity': 'IMMEDIATE',
      'recommended_action_plan': 'Deliver insulin and medical supplies immediately.',
      'recommended_resource': 'Medical kit & cold bag',
      'volunteer_instruction': 'Verify patient identity and hand over insulated medicines.',
      'assigned_at': '2026-12-03T11:00:00Z',
    };

    setUp(() {
      dio = Dio(BaseOptions(baseUrl: 'https://api.raahai.org'));
      repository = VolunteerTasksRepository(dio);
    });

    test('listMyTasks queries GET /volunteer/tasks with filters', () async {
      adapter = _StubAdapter((options) {
        expect(options.method, equals('GET'));
        expect(options.path, equals('/volunteer/tasks'));
        expect(options.queryParameters['status'], equals('ASSIGNED'));
        expect(options.queryParameters['page'], equals(1));

        return _jsonResponse({
          'pagination': {
            'page': 1,
            'limit': 20,
            'total_records': 1,
            'total_pages': 1,
            'has_next': false,
            'has_prev': false,
          },
          'data': [sampleTaskJson],
        });
      });
      dio.httpClientAdapter = adapter;

      final result = await repository.listMyTasks(
        filter: const VolunteerTaskListFilter(
          status: VolunteerTaskStatus.assigned,
        ),
      );

      expect(result.pagination.totalRecords, equals(1));
      expect(result.data.length, equals(1));
      expect(result.data.first.ticketId, equals('RAAH-2026-0099'));
      expect(result.data.first.applicantName, equals('Fatima Begum'));
      expect(result.data.first.canStart, isTrue);
    });

    test('getTaskDetail queries GET /volunteer/tasks/{id}', () async {
      adapter = _StubAdapter((options) {
        expect(options.method, equals('GET'));
        expect(options.path, equals('/volunteer/tasks/disp-001'));

        return _jsonResponse(sampleTaskJson);
      });
      dio.httpClientAdapter = adapter;

      final task = await repository.getTaskDetail('disp-001');

      expect(task.dispatchId, equals('disp-001'));
      expect(task.ticketId, equals('RAAH-2026-0099'));
      expect(task.severityLevel, equals('CRITICAL'));
      expect(task.timeSensitivity, equals('IMMEDIATE'));
    });

    test('startTask posts POST /volunteer/tasks/{id}/start', () async {
      final inProgressJson = Map<String, dynamic>.from(sampleTaskJson)
        ..['dispatch_status'] = 'IN_PROGRESS'
        ..['workflow_status'] = 'IN_PROGRESS'
        ..['started_at'] = '2026-12-03T11:15:00Z';

      adapter = _StubAdapter((options) {
        expect(options.method, equals('POST'));
        expect(options.path, equals('/volunteer/tasks/disp-001/start'));

        return _jsonResponse(inProgressJson);
      });
      dio.httpClientAdapter = adapter;

      final task = await repository.startTask('disp-001');

      expect(task.dispatchStatus, equals(VolunteerTaskStatus.inProgress));
      expect(task.isInProgress, isTrue);
      expect(task.startedAt, isNotNull);
    });

    test('submitCompletion posts POST /volunteer/tasks/{id}/submit-completion',
        () async {
      final submittedJson = Map<String, dynamic>.from(sampleTaskJson)
        ..['dispatch_status'] = 'DELIVERY_SUBMITTED'
        ..['workflow_status'] = 'DELIVERY_SUBMITTED'
        ..['delivery_note'] = 'Supplies delivered to Fatima Begum at her home.'
        ..['proof_url'] = 'https://storage.raahai.org/proofs/delivery-1.jpg'
        ..['delivery_submitted_at'] = '2026-12-03T12:00:00Z';

      adapter = _StubAdapter((options) {
        expect(options.method, equals('POST'));
        expect(options.path, equals('/volunteer/tasks/disp-001/submit-completion'));
        final body = options.data as Map<String, dynamic>;
        expect(body['delivery_note'],
            equals('Supplies delivered to Fatima Begum at her home.'));
        expect(body['proof_url'],
            equals('https://storage.raahai.org/proofs/delivery-1.jpg'));

        return _jsonResponse(submittedJson);
      });
      dio.httpClientAdapter = adapter;

      final task = await repository.submitCompletion(
        dispatchId: 'disp-001',
        input: const SubmitCompletionInput(
          deliveryNote: 'Supplies delivered to Fatima Begum at her home.',
          proofUrl: 'https://storage.raahai.org/proofs/delivery-1.jpg',
        ),
      );

      expect(task.dispatchStatus, equals(VolunteerTaskStatus.deliverySubmitted));
      expect(task.isSubmitted, isTrue);
      expect(task.deliveryNote,
          equals('Supplies delivered to Fatima Begum at her home.'));
      expect(task.proofUrl,
          equals('https://storage.raahai.org/proofs/delivery-1.jpg'));
    });

    test('translates DioException to AppException', () async {
      adapter = _StubAdapter((options) {
        throw DioException(
          requestOptions: options,
          response: Response(
            requestOptions: options,
            statusCode: 404,
            data: {'detail': 'Task not found'},
          ),
          type: DioExceptionType.badResponse,
        );
      });
      dio.httpClientAdapter = adapter;

      expect(
        () => repository.getTaskDetail('non-existent'),
        throwsA(isA<AppException>()),
      );
    });
  });
}
