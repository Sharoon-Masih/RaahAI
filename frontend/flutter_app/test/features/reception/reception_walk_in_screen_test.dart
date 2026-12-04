import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:raahai/core/theme/app_theme.dart';
import 'package:raahai/features/applicant/data/models/application_enums.dart';
import 'package:raahai/features/applicant/data/models/application_models.dart';
import 'package:raahai/features/reception/data/reception_repository.dart';
import 'package:raahai/features/reception/presentation/reception_walk_in_screen.dart';

class FakeReceptionRepository implements ReceptionRepository {
  SubmitApplicationInput? lastSubmittedInput;

  @override
  Future<SubmitApplicationResult> createWalkIn(SubmitApplicationInput input) async {
    lastSubmittedInput = input;
    return const SubmitApplicationResult(
      success: true,
      message: 'Walk-in application registered successfully',
      applicationId: 'test-app-uuid-999',
      ticketId: 'RAAH-2026-WALKIN',
      workflowStatus: WorkflowStatus.aiProcessing,
      isDuplicate: false,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  Widget buildTestWidget({required FakeReceptionRepository repo}) {
    return ProviderScope(
      overrides: [
        receptionRepositoryProvider.overrideWithValue(repo),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        home: const ReceptionWalkInScreen(),
      ),
    );
  }

  group('ReceptionWalkInScreen Tests', () {
    testWidgets('renders all citizen identification and aid requisition inputs',
        (tester) async {
      tester.view.physicalSize = const Size(900, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final fakeRepo = FakeReceptionRepository();

      await tester.pumpWidget(buildTestWidget(repo: fakeRepo));
      await tester.pumpAndSettle();

      expect(find.text('New Walk-In / Telephone Intake'), findsOneWidget);
      expect(find.text('Reception Direct Intake'), findsOneWidget);
      expect(find.text('Structured Form'), findsOneWidget);
      expect(find.text('Verbatim Transcript / Audio Notes'), findsOneWidget);

      expect(find.text('Applicant Full Name *'), findsOneWidget);
      expect(find.text('Contact Phone Number *'), findsOneWidget);
      expect(find.text('Location / City / Area *'), findsOneWidget);
      expect(find.text('Crisis Category *'), findsOneWidget);
      expect(find.text('Family size'), findsOneWidget);
      expect(
        find.text('Estimated Monthly Household Income (PKR) *'),
        findsOneWidget,
      );
      expect(
        find.text('Register & Route to AI Pipeline'),
        findsOneWidget,
      );
    });

    testWidgets('toggles between structured form and verbatim audio notes mode',
        (tester) async {
      tester.view.physicalSize = const Size(900, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final fakeRepo = FakeReceptionRepository();

      await tester.pumpWidget(buildTestWidget(repo: fakeRepo));
      await tester.pumpAndSettle();

      // Tap on Verbatim Transcript mode
      await tester.tap(find.text('Verbatim Transcript / Audio Notes'));
      await tester.pumpAndSettle();

      expect(
        find.text('Verbatim Intake / Raw Audio Transcript'),
        findsOneWidget,
      );

      // Tap back to Structured Form mode
      await tester.tap(find.text('Structured Form'));
      await tester.pumpAndSettle();

      expect(find.text('1. Citizen Identification'), findsOneWidget);
    });

    testWidgets('validates required fields on empty submit', (tester) async {
      tester.view.physicalSize = const Size(900, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final fakeRepo = FakeReceptionRepository();

      await tester.pumpWidget(buildTestWidget(repo: fakeRepo));
      await tester.pumpAndSettle();

      // Trigger submit with blank fields
      await tester.tap(find.text('Register & Route to AI Pipeline'));
      await tester.pumpAndSettle();

      expect(
        find.text('Applicant name is required (min 2 characters).'),
        findsOneWidget,
      );
      expect(find.text('Phone number is required.'), findsOneWidget);
      expect(
        find.text('Please enter applicant\'s city and area.'),
        findsOneWidget,
      );
      expect(fakeRepo.lastSubmittedInput, isNull);
    });
  });
}
