import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:raahai/core/network/dio_client.dart';
import 'package:raahai/core/theme/app_theme.dart';
import 'package:raahai/features/applicant/data/models/application_enums.dart';
import 'package:raahai/features/reception/application/reception_case_detail_controller.dart';
import 'package:raahai/features/reception/data/models/reception_models.dart';
import 'package:raahai/features/reception/data/reception_repository.dart';
import 'package:raahai/features/reception/presentation/reception_case_detail_screen.dart';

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

  final sampleDetailJson = <String, dynamic>{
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
    'severity_level': 'CRITICAL',
    'time_sensitivity': 'IMMEDIATE',
    'assigned_volunteer_name': null,
    'created_at': '2026-12-02T17:55:36.846875',
    'updated_at': '2026-12-02T17:55:43.370149',
    'applicant_user_id': 'e4f1d0e9-09d2-4b5b-b581-85e2b16cf41e',
    'submitted_by_user_id': 'e4f1d0e9-09d2-4b5b-b581-85e2b16cf41e',
    'raw_input': 'Name: Fatima Zahra\nPhone: +923009988771',
    'location_raw': 'Sector 4, North Karachi',
    'has_children': true,
    'medical_emergency': false,
    'language_detected': 'Urdu',
    'description_original': 'راشن بالکل ختم ہے اور بچے بھوکے ہیں۔ فوری مدد درکار ہے۔',
    'description_en': 'Ration is completely finished and children are hungry.',
    'objection_raised_at': null,
    'last_resubmitted_at': null,
    'reviewed_by_id': null,
    'reviewed_at': null,
    'admin_notes': null,
    'rejection_reason': null,
    'ai_assessment': {
      'id': '263f5d7e-aa42-46c1-889d-c730b5ede56f',
      'application_id': '85f93c22-d846-4edb-b3e1-54727571741c',
      'pipeline_status': 'COMPLETED',
      'pipeline_stage': 'dispatch_recommendation',
      'validation_status': null,
      'validation_reasons': <String>[],
      'fraud_signals': <String>[],
      'severity_score': 8.5,
      'severity_level': 'CRITICAL',
      'time_sensitivity': 'IMMEDIATE',
      'key_insight': 'Deterministic scoring used — Gemini unavailable.',
      'scoring_breakdown': {
        'base_score': 5.0,
        'additions': [
          {'reason': 'Zero income', 'points': 2.5},
          {'reason': 'Large family (5+)', 'points': 1.0},
        ],
        'final_score': 8.5,
      },
      'compound_crisis_detected': false,
      'delay_consequence': 'If not addressed promptly, this case may escalate.',
      'location_risk_factor': 'unknown',
      'recommended_action_plan': '1. Contact family\n2. Dispatch nearest volunteer',
      'recommended_resource': 'Standard food relief package for family of 5.',
      'recommended_volunteer_profile': 'Available field volunteer in Sector 4, North Karachi.',
      'recommended_volunteer_id': null,
      'suggested_sms_draft': null,
      'stage_errors': <String>[],
      'gemini_calls_count': 6,
      'processed_at': '2026-12-02T17:55:43.351590',
    },
    'active_dispatch': null,
    'status_logs': [
      {
        'id': '7797a79d-cd29-4ddb-94be-c9826b861019',
        'from_status': null,
        'to_status': 'SUBMITTED',
        'changed_by_id': 'e4f1d0e9-09d2-4b5b-b581-85e2b16cf41e',
        'note': 'Submitted via USER_APP',
        'created_at': '2026-12-02T17:55:36.857716',
      },
      {
        'id': '9879ca1f-f18a-4f90-85b9-8c42a34afb92',
        'from_status': 'AI_PROCESSING',
        'to_status': 'PENDING_REVIEW',
        'changed_by_id': null,
        'note': 'AI pipeline completed; awaiting Reception review.',
        'created_at': '2026-12-02T17:55:43.390317',
      },
    ],
    'agent_traces': [
      {
        'id': '8f33b72c-fe00-4c93-a19d-cb3d636f1156',
        'run_number': 1,
        'agent_name': 'IntakeAgent',
        'action': 'INTAKE_PROCESSED',
        'reasoning': 'Raw intake normalized into structured CaseObject.',
        'tool_calls': <String>['mcp_parse_text'],
        'output_summary': 'Applicant extracted with food crisis',
        'created_at': '2026-12-02T17:55:37.000000',
      },
      {
        'id': '8f33b72c-fe00-4c93-a19d-cb3d636f1157',
        'run_number': 1,
        'agent_name': 'SeverityImpactAgent',
        'action': 'SEVERITY_SCORED',
        'reasoning': 'Score computed as 8.5 CRITICAL due to zero income.',
        'tool_calls': <String>[],
        'output_summary': 'CRITICAL / IMMEDIATE priority',
        'created_at': '2026-12-02T17:55:38.000000',
      },
    ],
  };

  group('ReceptionCaseDetail Model Tests', () {
    test('parses full backend JSON payload correctly', () {
      final detail = ReceptionCaseDetail.fromJson(sampleDetailJson);

      expect(detail.id, '85f93c22-d846-4edb-b3e1-54727571741c');
      expect(detail.ticketId, 'RAAH-20261202-3AC600');
      expect(detail.summary.applicantName, 'Fatima Zahra');
      expect(detail.summary.workflowStatus, WorkflowStatus.pendingReview);
      expect(detail.hasChildren, isTrue);
      expect(detail.medicalEmergency, isFalse);
      expect(detail.languageDetected, 'Urdu');
      expect(detail.descriptionEn, contains('hungry'));
      expect(detail.aiAssessment, isNotNull);
      expect(detail.aiAssessment!.severityScore, 8.5);
      expect(detail.aiAssessment!.pipelineStatus, 'COMPLETED');
      expect(detail.statusLogs.length, 2);
      expect(detail.agentTraces.length, 2);
      expect(detail.agentTraces.first.agentName, 'IntakeAgent');
    });
  });

  group('ReceptionCaseDetailController Tests', () {
    test('loads detail and handles approve action', () async {
      final dio = Dio(BaseOptions(baseUrl: 'https://test.api'));
      dio.httpClientAdapter = _DetailStubAdapter((options) async {
        if (options.path.contains('/approve')) {
          final approvedJson = Map<String, dynamic>.from(sampleDetailJson);
          approvedJson['workflow_status'] = 'APPROVED';
          return _json(200, approvedJson);
        }
        return _json(200, sampleDetailJson);
      });

      final repository = ReceptionRepository(dio);
      final controller = ReceptionCaseDetailController(
        repository,
        '85f93c22-d846-4edb-b3e1-54727571741c',
      );

      await controller.load();

      expect(controller.state.detail, isNotNull);
      expect(controller.state.detail!.ticketId, 'RAAH-20261202-3AC600');
      expect(controller.state.detail!.workflowStatus, WorkflowStatus.pendingReview);

      final success = await controller.approve(notes: 'Verified eligibility');
      expect(success, isTrue);
      expect(controller.state.detail!.workflowStatus, WorkflowStatus.approved);
      expect(controller.state.actionSuccessMessage, isNotNull);

      controller.dispose();
    });
  });

  group('ReceptionCaseDetailScreen Widget Tests', () {
    testWidgets('renders case detail with AI intelligence card and action buttons',
        (tester) async {
      tester.view.physicalSize = const Size(900, 6000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final dio = Dio(BaseOptions(baseUrl: 'https://test.api'));
      dio.httpClientAdapter = _DetailStubAdapter((options) async {
        return _json(200, sampleDetailJson);
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            dioProvider.overrideWithValue(dio),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const ReceptionCaseDetailScreen(
              applicationId: '85f93c22-d846-4edb-b3e1-54727571741c',
            ),
          ),
        ),
      );

      // Pump through async loads
      await tester.pump();
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(find.text('RAAH-20261202-3AC600'), findsAtLeast(1));
      expect(find.text('Fatima Zahra'), findsOneWidget);
      expect(find.text('AI Intelligence Assessment'), findsOneWidget);
      expect(find.text('8.5'), findsOneWidget);
      expect(find.text('Approve'), findsOneWidget);
      expect(find.text('Assign'), findsOneWidget);
    });
  });
}
