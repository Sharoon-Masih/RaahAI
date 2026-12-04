import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:raahai/core/network/pagination_meta.dart';
import 'package:raahai/core/theme/app_theme.dart';
import 'package:raahai/features/applicant/data/models/application_enums.dart';
import 'package:raahai/features/applicant/data/models/application_models.dart';
import 'package:raahai/features/reception/data/models/ai_assessment_model.dart';
import 'package:raahai/features/reception/data/models/reception_models.dart';
import 'package:raahai/features/reception/data/models/volunteer_models.dart';
import 'package:raahai/features/reception/data/volunteers_repository.dart';
import 'package:raahai/features/reception/presentation/widgets/reception_case_actions_sheet.dart';

class FakeVolunteersRepository implements VolunteersRepository {
  @override
  Future<VolunteerListPage> listVolunteers({
    String? city,
    bool? available,
    String? search,
    int page = 1,
    int limit = 20,
  }) async {
    return const VolunteerListPage(
      pagination: PaginationMeta(
        page: 1,
        limit: 20,
        totalRecords: 2,
        totalPages: 1,
        hasNext: false,
        hasPrev: false,
      ),
      data: [
        Volunteer(
          id: 'vol-1',
          fullName: 'Ali Raza',
          phone: '+923001234567',
          city: 'Karachi',
          area: 'Orangi Town',
          isAvailable: true,
          activeAssignmentsCount: 1,
        ),
        Volunteer(
          id: 'vol-2',
          fullName: 'Fatima Noor',
          phone: '+923007654321',
          city: 'Karachi',
          area: 'Korangi',
          isAvailable: true,
          activeAssignmentsCount: 0,
        ),
      ],
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  final now = DateTime(2026, 12, 1, 10, 0);
  final sampleDetail = ReceptionCaseDetail(
    summary: Application(
      id: 'app-1',
      ticketId: 'RAAH-2026-0001',
      submissionSource: SubmissionSource.reception,
      applicantName: 'Muhammad Hashim',
      phone: '+923001112233',
      locationNormalized: 'Orangi Town, Karachi',
      crisisType: CrisisType.food,
      familySize: 5,
      incomeMonthly: 0,
      workflowStatus: WorkflowStatus.pendingReview,
      severityLevel: 'HIGH',
      severityScore: 8.0,
      timeSensitivity: 'IMMEDIATE',
      createdAt: now,
      updatedAt: now,
    ),
    submittedByUserId: 'user-1',
    rawInput: 'Family of 5 with no food rations remaining.',
    aiAssessment: const AiAssessment(
      id: 'ai-1',
      applicationId: 'app-1',
      pipelineStatus: 'COMPLETED',
      pipelineStage: 'DISPATCHED',
      recommendedActionPlan: 'Distribute 1x Emergency Food Hamper',
      suggestedSmsDraft: 'RaahAI: Case RAAH-2026-0001 dispatched for Food delivery.',
      recommendedVolunteerId: 'vol-1',
      recommendedVolunteerProfile: 'Food distribution lead with two-wheeler',
    ),
  );

  Widget createSubject({
    required ReceptionCaseDetail detail,
    required ReceptionActionType initialAction,
    Future<void> Function({String? notes, String? volunteerId, String? volunteerInstruction, String? smsText})? onApprove,
    Future<void> Function({required String volunteerId, String? instruction, String? smsText})? onAssignVolunteer,
    Future<void> Function({required List<String> reasons, String? adminNotes})? onRaiseObjection,
    Future<void> Function({required String reason, String? adminNotes})? onReject,
    Future<void> Function({String? completionNote})? onComplete,
    Future<void> Function({required String reason})? onReopen,
  }) {
    return ProviderScope(
      overrides: [
        volunteersRepositoryProvider.overrideWithValue(FakeVolunteersRepository()),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: ReceptionCaseActionsSheet(
            detail: detail,
            initialAction: initialAction,
            onApprove: onApprove ?? ({notes, volunteerId, volunteerInstruction, smsText}) async {},
            onAssignVolunteer: onAssignVolunteer ?? ({required volunteerId, instruction, smsText}) async {},
            onRaiseObjection: onRaiseObjection ?? ({required reasons, adminNotes}) async {},
            onReject: onReject ?? ({required reason, adminNotes}) async {},
            onComplete: onComplete ?? ({completionNote}) async {},
            onReopen: onReopen ?? ({required reason}) async {},
          ),
        ),
      ),
    );
  }

  group('ReceptionCaseActionsSheet Tests', () {
    testWidgets('renders header with ticket ID and applicant name', (tester) async {
      await tester.pumpWidget(
        createSubject(
          detail: sampleDetail,
          initialAction: ReceptionActionType.approve,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Case Action: RAAH-2026-0001'), findsOneWidget);
      expect(find.text('Muhammad Hashim'), findsOneWidget);
      expect(find.text('Confirm Approval'), findsOneWidget);
    });

    testWidgets('executes approval action with admin notes', (tester) async {
      String? recordedNotes;
      await tester.pumpWidget(
        createSubject(
          detail: sampleDetail,
          initialAction: ReceptionActionType.approve,
          onApprove: ({notes, volunteerId, volunteerInstruction, smsText}) async {
            recordedNotes = notes;
          },
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byType(TextField).first,
        'Approved by committee after CNIC verification.',
      );
      await tester.tap(find.text('Confirm Approval'));
      await tester.pumpAndSettle();

      expect(recordedNotes, 'Approved by committee after CNIC verification.');
    });

    testWidgets('renders volunteer directory picker for assign volunteer action', (tester) async {
      String? assignedId;
      await tester.pumpWidget(
        createSubject(
          detail: sampleDetail,
          initialAction: ReceptionActionType.assignVolunteer,
          onAssignVolunteer: ({required volunteerId, instruction, smsText}) async {
            assignedId = volunteerId;
          },
        ),
      );
      await tester.pumpAndSettle();

      // Volunteer options should appear
      expect(find.text('Ali Raza'), findsOneWidget);
      expect(find.text('Fatima Noor'), findsOneWidget);

      await tester.tap(find.text('Fatima Noor'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Assign & Dispatch'));
      await tester.pumpAndSettle();

      expect(assignedId, 'vol-2');
    });

    testWidgets('renders objection reasons checklist and submits selected objections', (tester) async {
      List<String>? recordedReasons;
      await tester.pumpWidget(
        createSubject(
          detail: sampleDetail,
          initialAction: ReceptionActionType.raiseObjection,
          onRaiseObjection: ({required reasons, adminNotes}) async {
            recordedReasons = reasons;
          },
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Missing or invalid CNIC documentation'), findsOneWidget);
      expect(find.text('Duplicate application in current cycle'), findsOneWidget);

      await tester.tap(find.text('Missing or invalid CNIC documentation'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Submit Objection'));
      await tester.pumpAndSettle();

      expect(recordedReasons, contains('Missing or invalid CNIC documentation'));
    });
  });
}
