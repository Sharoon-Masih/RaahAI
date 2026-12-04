import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:raahai/core/network/app_exception.dart';
import 'package:raahai/core/network/pagination_meta.dart';
import 'package:raahai/core/storage/token_storage.dart';
import 'package:raahai/core/theme/app_theme.dart';
import 'package:raahai/core/widgets/error_state.dart';
import 'package:raahai/core/widgets/phone_link.dart';
import 'package:raahai/features/auth/application/session_controller.dart';
import 'package:raahai/features/auth/data/models/user_model.dart';
import 'package:raahai/features/volunteer/data/models/volunteer_task_models.dart';
import 'package:raahai/features/volunteer/data/volunteer_tasks_repository.dart';
import 'package:raahai/features/volunteer/presentation/volunteer_task_detail_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _StubVolunteerTasksRepository implements VolunteerTasksRepository {
  _StubVolunteerTasksRepository({
    required this.task,
    this.shouldThrowOnLoad = false,
  });

  VolunteerTask task;
  final bool shouldThrowOnLoad;
  int startCallCount = 0;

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
  Future<VolunteerTask> getTaskDetail(String dispatchId) async {
    if (shouldThrowOnLoad) {
      throw const ServerException(
        message: 'Task access forbidden',
        statusCode: 403,
      );
    }
    return task;
  }

  @override
  Future<VolunteerTask> startTask(String dispatchId) async {
    startCallCount++;
    task = task.copyWith(
      dispatchStatus: VolunteerTaskStatus.inProgress,
      workflowStatus: 'IN_PROGRESS',
      startedAt: DateTime(2026, 12, 3, 16, 0),
    );
    return task;
  }

  @override
  Future<VolunteerTask> submitCompletion({
    required String dispatchId,
    required SubmitCompletionInput input,
  }) =>
      throw UnimplementedError();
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

  group('VolunteerTaskDetailScreen Widget Tests (T6.4)', () {
    testWidgets('renders case summary, contact PhoneLink, Maps, instruction & Start task',
        (tester) async {
      tester.view.physicalSize = const Size(900, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final storage = SecureTokenStorage(forceWebFallback: true);
      final fakeRepo = _StubVolunteerTasksRepository(
        task: VolunteerTask(
          dispatchId: 'disp-1',
          applicationId: 'app-1',
          ticketId: 'RAAH-2026-042',
          dispatchStatus: VolunteerTaskStatus.assigned,
          workflowStatus: 'ASSIGNED',
          applicantName: 'Zainab Bibi',
          applicantPhone: '+923001234567',
          location: 'House 12, Lyari Sector 4, Karachi',
          crisisType: 'food',
          familySize: 5,
          severityLevel: 'HIGH',
          severityScore: 8.2,
          timeSensitivity: 'IMMEDIATE',
          volunteerInstruction: 'Call before arrival and deliver 10kg ration.',
          recommendedResource: '2 Ration Kits',
          assignedAt: now,
        ),
      );

      final container = ProviderContainer(
        overrides: [
          tokenStorageProvider.overrideWithValue(storage),
          volunteerTasksRepositoryProvider.overrideWithValue(fakeRepo),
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
          child: MaterialApp(
            theme: AppTheme.light,
            home: const MediaQuery(
              data: MediaQueryData(size: Size(360, 800)),
              child: VolunteerTaskDetailScreen(dispatchId: 'disp-1'),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Task #RAAH-2026-042'), findsOneWidget);
      expect(find.text('Zainab Bibi'), findsOneWidget);
      expect(find.byType(PhoneLink), findsOneWidget);
      expect(find.text('Open in Maps'), findsOneWidget);
      expect(find.text('Volunteer Instruction'), findsOneWidget);
      expect(
        find.text('Call before arrival and deliver 10kg ration.'),
        findsOneWidget,
      );
      expect(find.text('Start task'), findsOneWidget);

      // Tap "Start task" -> moves status to IN_PROGRESS and updates button
      await tester.tap(find.text('Start task'));
      await tester.pumpAndSettle();

      expect(fakeRepo.startCallCount, equals(1));
      expect(find.text('In Progress'), findsWidgets);
      expect(find.text('Submit proof'), findsOneWidget);
    });

    testWidgets('shows Reception reopen reason banner at the top when reopened',
        (tester) async {
      tester.view.physicalSize = const Size(900, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final storage = SecureTokenStorage(forceWebFallback: true);
      final fakeRepo = _StubVolunteerTasksRepository(
        task: VolunteerTask(
          dispatchId: 'disp-2',
          applicationId: 'app-2',
          ticketId: 'RAAH-2026-055',
          dispatchStatus: VolunteerTaskStatus.inProgress,
          workflowStatus: 'IN_PROGRESS',
          applicantName: 'Bilal Ahmed',
          location: 'Korangi, Karachi',
          crisisType: 'medical',
          verificationNote: 'Proof photo blurry, please upload clearer image.',
          assignedAt: now,
        ),
      );

      final container = ProviderContainer(
        overrides: [
          tokenStorageProvider.overrideWithValue(storage),
          volunteerTasksRepositoryProvider.overrideWithValue(fakeRepo),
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
          child: MaterialApp(
            theme: AppTheme.light,
            home: const MediaQuery(
              data: MediaQueryData(size: Size(360, 800)),
              child: VolunteerTaskDetailScreen(dispatchId: 'disp-2'),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();
      expect(find.text('Reopened by Reception'), findsOneWidget);
      expect(
        find.text('Proof photo blurry, please upload clearer image.'),
        findsOneWidget,
      );
      expect(find.text('Resubmit proof'), findsWidgets);
    });

    testWidgets('renders ErrorState when task load fails', (tester) async {
      tester.view.physicalSize = const Size(900, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final storage = SecureTokenStorage(forceWebFallback: true);
      final fakeRepo = _StubVolunteerTasksRepository(
        shouldThrowOnLoad: true,
        task: VolunteerTask(
          dispatchId: 'disp-3',
          applicationId: 'app-3',
          ticketId: 'RAAH-2026-099',
          dispatchStatus: VolunteerTaskStatus.assigned,
          workflowStatus: 'ASSIGNED',
          assignedAt: now,
        ),
      );

      final container = ProviderContainer(
        overrides: [
          tokenStorageProvider.overrideWithValue(storage),
          volunteerTasksRepositoryProvider.overrideWithValue(fakeRepo),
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
          child: MaterialApp(
            theme: AppTheme.light,
            home: const MediaQuery(
              data: MediaQueryData(size: Size(360, 800)),
              child: VolunteerTaskDetailScreen(dispatchId: 'disp-3'),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();
      expect(find.byType(ErrorState), findsOneWidget);
      expect(find.textContaining('Task access forbidden'), findsOneWidget);
    });
  });
}
