import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:raahai/core/theme/app_theme.dart';
import 'package:raahai/features/reception/data/models/ai_assessment_model.dart';
import 'package:raahai/features/reception/presentation/widgets/ai_trace_viewer_drawer.dart';

void main() {
  final sampleTraces = [
    AgentTrace(
      id: 'trace-1',
      runNumber: 1,
      agentName: 'IntakeAgent',
      action: 'INTAKE_PROCESSED',
      reasoning: 'Extracted structured CaseObject from raw submission and detected language as Urdu.',
      toolCalls: const ['parse_raw_input', 'normalize_location'],
      outputSummary: 'Applicant request structured successfully.',
      createdAt: DateTime.now().subtract(const Duration(minutes: 5)),
    ),
    AgentTrace(
      id: 'trace-2',
      runNumber: 1,
      agentName: 'ValidationAgent',
      action: 'VALIDATION_PASSED',
      reasoning: 'Verified CNIC structure, checked duplicate history (0 matches), no fraud signals.',
      toolCalls: const ['check_duplicate_records', 'validate_phone_format'],
      outputSummary: 'Case marked VALID.',
      createdAt: DateTime.now().subtract(const Duration(minutes: 4)),
    ),
    AgentTrace(
      id: 'trace-3',
      runNumber: 1,
      agentName: 'SeverityImpactAgent',
      action: 'SEVERITY_SCORED',
      reasoning: 'Scored 8.5/10 due to acute medical urgency (+3) and zero household income (+2).',
      toolCalls: const ['compute_severity_matrix'],
      outputSummary: 'Severity level set to CRITICAL.',
      createdAt: DateTime.now().subtract(const Duration(minutes: 3)),
    ),
    AgentTrace(
      id: 'trace-4',
      runNumber: 1,
      agentName: 'ActionAgent',
      action: 'ACTION_GENERATED',
      reasoning: 'Formulated rapid response package: Emergency medical dispensary voucher + immediate volunteer dispatch.',
      toolCalls: const ['match_ngo_inventory', 'query_volunteer_roster'],
      outputSummary: 'Action plan created.',
      createdAt: DateTime.now().subtract(const Duration(minutes: 2)),
    ),
    AgentTrace(
      id: 'trace-5',
      runNumber: 1,
      agentName: 'DispatchAgent',
      action: 'DISPATCH_PREPARED',
      reasoning: 'Assigned nearest volunteer Ali Raza and generated SMS dispatch alert.',
      toolCalls: const ['google_sheets_append', 'sms_gateway_send'],
      outputSummary: 'Dispatch queue updated.',
      createdAt: DateTime.now().subtract(const Duration(minutes: 1)),
    ),
  ];

  const sampleAiAssessment = AiAssessment(
    id: 'ai-123',
    applicationId: 'app-456',
    pipelineStatus: 'COMPLETED',
    pipelineStage: 'DISPATCHED',
    severityScore: 8.5,
    severityLevel: 'CRITICAL',
    timeSensitivity: 'IMMEDIATE',
    geminiCallsCount: 4,
  );

  Widget createSubject({
    List<AgentTrace> traces = const [],
    AiAssessment? aiAssessment,
    VoidCallback? onClose,
  }) {
    return MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: AiTraceViewerDrawer(
          traces: traces,
          aiAssessment: aiAssessment,
          onClose: onClose,
        ),
      ),
    );
  }

  group('AiTraceViewerDrawer Tests', () {
    testWidgets('renders drawer header, status, stage, and total steps', (tester) async {
      tester.view.physicalSize = const Size(900, 6000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        createSubject(
          traces: sampleTraces,
          aiAssessment: sampleAiAssessment,
        ),
      );
      await tester.pumpAndSettle();

      // Drawer Header elements
      expect(find.text('AI Decision Traces'), findsOneWidget);
      expect(find.text('Autonomous multi-agent execution pipeline'), findsOneWidget);
      expect(find.text('COMPLETED'), findsOneWidget);
      expect(find.text('Stage: DISPATCHED'), findsOneWidget);
      expect(find.text('4 LLM Calls'), findsOneWidget);
      expect(find.text('5 steps logged'), findsOneWidget);
    });

    testWidgets('renders 5-agent pipeline progress ribbon', (tester) async {
      tester.view.physicalSize = const Size(900, 6000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        createSubject(
          traces: sampleTraces,
          aiAssessment: sampleAiAssessment,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('5-AGENT HUMANITARIAN PIPELINE'), findsOneWidget);
      expect(find.text('Intake'), findsWidgets);
      expect(find.text('Validation'), findsWidgets);
      expect(find.text('Severity'), findsWidgets);
      expect(find.text('Action'), findsWidgets);
      expect(find.text('Dispatch'), findsWidgets);
    });

    testWidgets('displays all trace steps with agent names and tool call chips', (tester) async {
      tester.view.physicalSize = const Size(900, 6000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        createSubject(
          traces: sampleTraces,
          aiAssessment: sampleAiAssessment,
        ),
      );
      await tester.pumpAndSettle();

      // Check agent names rendered
      expect(find.text('Intake Agent'), findsWidgets);
      expect(find.text('Validation Agent'), findsWidgets);
      expect(find.text('Severity & Impact Agent'), findsWidgets);
      expect(find.text('Action Generation Agent'), findsWidgets);
      expect(find.text('Dispatch Agent'), findsWidgets);

      // Check actions rendered
      expect(find.text('INTAKE_PROCESSED'), findsOneWidget);
      expect(find.text('VALIDATION_PASSED'), findsOneWidget);
      expect(find.text('SEVERITY_SCORED'), findsOneWidget);
      expect(find.text('ACTION_GENERATED'), findsOneWidget);
      expect(find.text('DISPATCH_PREPARED'), findsOneWidget);

      // Check tool call chips rendered
      expect(find.text('parse_raw_input'), findsOneWidget);
      expect(find.text('normalize_location'), findsOneWidget);
      expect(find.text('check_duplicate_records'), findsOneWidget);
      expect(find.text('compute_severity_matrix'), findsOneWidget);
    });

    testWidgets('displays empty state when traces list is empty', (tester) async {
      tester.view.physicalSize = const Size(900, 6000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        createSubject(
          traces: const [],
          aiAssessment: null,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('No Execution Traces Found'), findsOneWidget);
      expect(find.text('0 steps logged'), findsOneWidget);
    });

    testWidgets('invokes onClose when close button or footer close is tapped', (tester) async {
      tester.view.physicalSize = const Size(900, 6000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var closed = false;
      await tester.pumpWidget(
        createSubject(
          traces: sampleTraces,
          aiAssessment: sampleAiAssessment,
          onClose: () => closed = true,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();

      expect(closed, isTrue);
    });
  });
}
