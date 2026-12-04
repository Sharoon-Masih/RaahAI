import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:raahai/core/network/dio_client.dart';
import 'package:raahai/core/theme/app_theme.dart';
import 'package:raahai/features/applicant/data/models/application_enums.dart';
import 'package:raahai/features/reception/application/reception_queue_controller.dart';
import 'package:raahai/features/reception/data/reception_repository.dart';
import 'package:raahai/features/reception/presentation/reception_case_queue_screen.dart';

class _QueueStubAdapter implements HttpClientAdapter {
  _QueueStubAdapter(this.onFetch);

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

  final sampleApplication = {
    'id': '85f93c22-d846-4edb-b3e1-54727571741c',
    'ticket_id': 'RAAH-20261202-3AC600',
    'submission_source': 'USER_APP',
    'workflow_status': 'PENDING_REVIEW',
    'applicant_name': 'Fatima Zahra',
    'phone': '+923009988771',
    'location_normalized': 'Sector 4, North Karachi',
    'crisis_type': 'food',
    'family_size': 5,
    'income_monthly': 0,
    'objection_source': null,
    'objection_reasons': <String>[],
    'resubmission_count': 0,
    'severity_score': 8.5,
    'severity_level': 'HIGH',
    'time_sensitivity': 'IMMEDIATE',
    'assigned_volunteer_name': 'Bilal Volunteer',
    'created_at': '2026-12-02T17:55:36.846875',
    'updated_at': '2026-12-02T17:55:36.897514',
  };

  group('ReceptionQueueController tests (T5.3)', () {
    test('fetches cases and updates query parameters on filter changes', () async {
      final seenQueries = <Map<String, dynamic>>[];

      final dio = Dio()
        ..httpClientAdapter = _QueueStubAdapter((options) async {
          seenQueries.add(Map<String, dynamic>.from(options.queryParameters));
          return _json(200, {
            'pagination': {
              'page': options.queryParameters['page'] ?? 1,
              'limit': 20,
              'total_records': 1,
              'total_pages': 1,
              'has_next': false,
              'has_prev': false,
            },
            'data': [sampleApplication],
          });
        });

      final repo = ReceptionRepository(dio);
      final controller = ReceptionQueueController(repo);

      // Initial load
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(controller.state.items.length, 1);
      expect(controller.state.items.first.ticketId, 'RAAH-20261202-3AC600');

      // Filter by workflow status
      controller.setWorkflowStatus(WorkflowStatus.pendingReview);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(seenQueries.last['workflow_status'], 'PENDING_REVIEW');

      // Filter by severity
      controller.setSeverityLevel('CRITICAL');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(seenQueries.last['severity_level'], 'CRITICAL');

      // Filter by crisis type
      controller.setCrisisType(CrisisType.food);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(seenQueries.last['crisis_type'], 'food');

      // Filter by source
      controller.setSubmissionSource(SubmissionSource.reception);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(seenQueries.last['submission_source'], 'RECEPTION');

      // Set sort by
      controller.setSortBy('severity');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(seenQueries.last['sort_by'], 'severity');

      // Search
      controller.setSearch('Fatima');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(seenQueries.last['search'], 'Fatima');

      // Clear filters
      controller.clearFilters();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(controller.state.search, '');
      expect(controller.state.workflowStatus, isNull);
      expect(controller.state.severityLevel, isNull);
      expect(controller.state.crisisType, isNull);
      expect(controller.state.submissionSource, isNull);
      expect(controller.state.sortBy, 'latest');
    });

    test('loadMore appends cases when hasMore is true', () async {
      final dio = Dio()
        ..httpClientAdapter = _QueueStubAdapter((options) async {
          final page = options.queryParameters['page'] as int? ?? 1;
          return _json(200, {
            'pagination': {
              'page': page,
              'limit': 20,
              'total_records': 2,
              'total_pages': 2,
              'has_next': page < 2,
              'has_prev': page > 1,
            },
            'data': [
              {
                ...sampleApplication,
                'id': 'app-page-$page',
                'ticket_id': 'RAAH-2026-$page',
              }
            ],
          });
        });

      final repo = ReceptionRepository(dio);
      final controller = ReceptionQueueController(repo);

      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(controller.state.items.length, 1);
      expect(controller.state.hasMore, isTrue);

      await controller.loadMore();
      expect(controller.state.items.length, 2);
      expect(controller.state.hasMore, isFalse);
    });
  });

  group('ReceptionCaseQueueScreen UI tests (T5.3)', () {
    testWidgets('renders header, search bar, and case card in queue', (tester) async {
      tester.view.physicalSize = const Size(1024, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final dio = Dio()
        ..httpClientAdapter = _QueueStubAdapter((options) async {
          return _json(200, {
            'pagination': {
              'page': 1,
              'limit': 20,
              'total_records': 1,
              'total_pages': 1,
              'has_next': false,
              'has_prev': false,
            },
            'data': [sampleApplication],
          });
        });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            dioProvider.overrideWithValue(dio),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const ReceptionCaseQueueScreen(),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Case Intake Queue'), findsOneWidget);
      expect(find.text('RAAH-20261202-3AC600'), findsOneWidget);
      expect(find.text('Fatima Zahra'), findsOneWidget);
      expect(find.text('New Walk-In'), findsOneWidget);
    });
  });
}
