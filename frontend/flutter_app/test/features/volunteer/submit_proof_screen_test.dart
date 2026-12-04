import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:raahai/core/network/pagination_meta.dart';
import 'package:raahai/core/storage/token_storage.dart';
import 'package:raahai/core/theme/app_theme.dart';
import 'package:raahai/features/auth/application/session_controller.dart';
import 'package:raahai/features/auth/data/models/user_model.dart';
import 'package:raahai/features/volunteer/data/models/volunteer_task_models.dart';
import 'package:raahai/features/volunteer/data/proof_upload_service.dart';
import 'package:raahai/features/volunteer/data/volunteer_tasks_repository.dart';
import 'package:raahai/features/volunteer/presentation/submit_proof_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

// 1x1 transparent PNG bytes for clean in-memory image preview testing.
final Uint8List _kSamplePngBytes = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);

class _FakeVolunteerTasksRepo implements VolunteerTasksRepository {
  _FakeVolunteerTasksRepo({required this.task});

  VolunteerTask task;
  SubmitCompletionInput? lastSubmittedInput;

  @override
  Future<VolunteerTaskListPage> listMyTasks({
    VolunteerTaskListFilter filter = const VolunteerTaskListFilter(),
  }) async {
    return VolunteerTaskListPage(
      data: [task],
      pagination: const PaginationMeta(
        totalRecords: 1,
        page: 1,
        limit: 20,
        totalPages: 1,
        hasNext: false,
        hasPrev: false,
      ),
    );
  }

  @override
  Future<VolunteerTask> getTaskDetail(String dispatchId) async => task;

  @override
  Future<VolunteerTask> startTask(String dispatchId) async => task;

  @override
  Future<VolunteerTask> submitCompletion({
    required String dispatchId,
    required SubmitCompletionInput input,
  }) async {
    lastSubmittedInput = input;
    task = task.copyWith(
      dispatchStatus: VolunteerTaskStatus.deliverySubmitted,
      workflowStatus: 'DELIVERY_SUBMITTED',
      deliveryNote: input.deliveryNote,
      proofUrl: input.proofUrl,
      deliverySubmittedAt: DateTime(2026, 12, 3, 16, 40),
    );
    return task;
  }
}

class _FakeProofUploadService implements ProofUploadService {
  static const String _returnedUrl = 'https://cdn.raahai.org/proof.jpg';
  int uploadCalls = 0;
  String? lastDispatchId;

  @override
  Future<ProofUploadResult> uploadProofImage({
    String? dispatchId,
    required Uint8List bytes,
    required String filename,
    required void Function(double progress) onProgress,
  }) async {
    uploadCalls++;
    lastDispatchId = dispatchId;
    onProgress(0.5);
    await Future<void>.delayed(const Duration(milliseconds: 10));
    onProgress(1.0);
    return const ProofUploadResult(proofUrl: _returnedUrl);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final now = DateTime(2026, 12, 3, 15, 0);

  const volunteerUser = User(
    id: 'vol-1',
    fullName: 'Tariq Volunteer',
    email: 'tariq.vol@raahai.org',
    role: UserRole.volunteer,
    isActive: true,
  );

  group('SubmitProofScreen Widget Tests (T6.5)', () {
    testWidgets('validates required delivery note, picks/uploads photo, and submits',
        (tester) async {
      tester.view.physicalSize = const Size(900, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final storage = SecureTokenStorage(forceWebFallback: true);
      final fakeRepo = _FakeVolunteerTasksRepo(
        task: VolunteerTask(
          dispatchId: 'disp-1',
          applicationId: 'app-1',
          ticketId: 'RAAH-2026-077',
          dispatchStatus: VolunteerTaskStatus.inProgress,
          workflowStatus: 'IN_PROGRESS',
          applicantName: 'Zainab Bibi',
          location: 'Lyari, Karachi',
          assignedAt: now,
        ),
      );
      final fakeUploader = _FakeProofUploadService();

      final router = GoRouter(
        initialLocation: '/volunteer/tasks/disp-1/submit',
        routes: [
          GoRoute(
            path: '/volunteer/tasks/:dispatchId/submit',
            builder: (_, state) => SubmitProofScreen(
              dispatchId: state.pathParameters['dispatchId']!,
              imagePickerOverride: (_) async => (
                bytes: _kSamplePngBytes,
                name: 'delivery_photo.png',
              ),
            ),
          ),
          GoRoute(
            path: '/volunteer/tasks/:dispatchId',
            builder: (_, __) => const Scaffold(body: Text('Task Detail Screen')),
          ),
        ],
      );

      final container = ProviderContainer(
        overrides: [
          tokenStorageProvider.overrideWithValue(storage),
          volunteerTasksRepositoryProvider.overrideWithValue(fakeRepo),
          proofUploadServiceProvider.overrideWithValue(fakeUploader),
        ],
      );
      addTearDown(container.dispose);

      await container.read(sessionControllerProvider.notifier).setSignedIn(
            user: volunteerUser,
            accessToken: 'acc',
            refreshToken: 'ref',
          );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            theme: AppTheme.light,
            routerConfig: router,
          ),
        ),
      );

      await tester.pumpAndSettle();

      // 1. Tapping Submit without delivery note triggers inline validation error
      await tester.tap(find.text('Submit Delivery Proof').last);
      await tester.pumpAndSettle();
      expect(find.text('Delivery note is required'), findsOneWidget);

      // 2. Pick photo from Gallery -> previews image, uploads with progress, fills proof URL
      await tester.tap(find.text('Gallery'));
      await tester.pumpAndSettle();
      expect(fakeUploader.uploadCalls, equals(1));
      expect(find.text('Proof photo uploaded successfully.'), findsOneWidget);
      expect(find.text('Replace photo'), findsOneWidget);

      // 3. Enter valid delivery note and submit
      await tester.enterText(
        find.byType(TextFormField).first,
        'Delivered 2 food ration bags and verified CNIC.',
      );
      await tester.tap(find.text('Submit Delivery Proof').last);
      await tester.pumpAndSettle();

      expect(fakeRepo.lastSubmittedInput, isNotNull);
      expect(
        fakeRepo.lastSubmittedInput!.deliveryNote,
        equals('Delivered 2 food ration bags and verified CNIC.'),
      );
      expect(
        fakeRepo.lastSubmittedInput!.proofUrl,
        equals('https://cdn.raahai.org/proof.jpg'),
      );
      // The success dialog auto-dismisses after 1400 ms, then the screen navigates.
      await tester.pump(const Duration(milliseconds: 1600));
      await tester.pumpAndSettle();
      expect(find.text('Task Detail Screen'), findsOneWidget);
      // Drain any remaining timers (snackbars, dialog dismiss) before teardown.
      await tester.pump(const Duration(seconds: 5));
    });
  });
}
