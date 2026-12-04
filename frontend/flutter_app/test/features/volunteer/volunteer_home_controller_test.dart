import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:raahai/core/network/app_exception.dart';
import 'package:raahai/core/network/dio_client.dart';
import 'package:raahai/core/network/pagination_meta.dart';
import 'package:raahai/core/storage/token_storage.dart';
import 'package:raahai/core/theme/app_theme.dart';
import 'package:raahai/core/widgets/empty_state.dart';
import 'package:raahai/core/widgets/error_state.dart';
import 'package:raahai/features/auth/application/session_controller.dart';
import 'package:raahai/features/auth/data/models/user_model.dart';
import 'package:raahai/features/notifications/data/notifications_repository.dart';
import 'package:raahai/features/volunteer/application/volunteer_home_controller.dart';
import 'package:raahai/features/volunteer/data/models/volunteer_task_models.dart';
import 'package:raahai/features/volunteer/data/volunteer_tasks_repository.dart';
import 'package:raahai/features/volunteer/presentation/volunteer_home_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _StubAdapter implements HttpClientAdapter {
  _StubAdapter(this.onFetch);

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

class _FakeVolunteerTasksRepository implements VolunteerTasksRepository {
  _FakeVolunteerTasksRepository({
    this.tasks = const [],
    this.shouldThrow = false,
  });

  List<VolunteerTask> tasks;
  bool shouldThrow;

  @override
  Future<VolunteerTaskListPage> listMyTasks({
    VolunteerTaskListFilter filter = const VolunteerTaskListFilter(),
  }) async {
    if (shouldThrow) {
      throw const ServerException(
        message: 'Database connection error',
        statusCode: 500,
      );
    }
    return VolunteerTaskListPage(
      data: tasks,
      pagination: PaginationMeta(
        totalRecords: tasks.length,
        page: filter.page,
        limit: filter.limit,
        totalPages: 1,
        hasNext: false,
        hasPrev: false,
      ),
    );
  }

  @override
  Future<VolunteerTask> getTaskDetail(String dispatchId) =>
      throw UnimplementedError();

  @override
  Future<VolunteerTask> startTask(String dispatchId) =>
      throw UnimplementedError();

  @override
  Future<VolunteerTask> submitCompletion({
    required String dispatchId,
    required SubmitCompletionInput input,
  }) =>
      throw UnimplementedError();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final now = DateTime(2026, 12, 3, 14, 0);

  const volunteerUser = User(
    id: 'vol-1',
    fullName: 'Tariq Volunteer',
    email: 'tariq.vol@raahai.org',
    role: UserRole.volunteer,
    isActive: true,
  );

  NotificationsRepository emptyNotifRepo() => NotificationsRepository(
        createDioClient(
          httpClientAdapter: _StubAdapter(
            (_) async => _json(200, {
              'unread_count': 2,
              'pagination': {
                'page': 1,
                'limit': 20,
                'total_records': 0,
                'total_pages': 0,
                'has_next': false,
                'has_prev': false,
              },
              'data': <dynamic>[],
            }),
          ),
        ),
      );

  group('VolunteerHomeState Unit Tests', () {
    final assignedTask1 = VolunteerTask(
      dispatchId: 'disp-1',
      applicationId: 'app-1',
      ticketId: 'RAAH-2026-001',
      dispatchStatus: VolunteerTaskStatus.assigned,
      workflowStatus: 'ASSIGNED',
      applicantName: 'Ahmed Ali',
      severityLevel: 'MEDIUM',
      severityScore: 5.0,
      timeSensitivity: 'TODAY',
      crisisType: 'food',
      assignedAt: now,
    );

    final assignedImmediateTask = VolunteerTask(
      dispatchId: 'disp-2',
      applicationId: 'app-2',
      ticketId: 'RAAH-2026-002',
      dispatchStatus: VolunteerTaskStatus.assigned,
      workflowStatus: 'ASSIGNED',
      applicantName: 'Fatima Bibi',
      severityLevel: 'CRITICAL',
      severityScore: 9.5,
      timeSensitivity: 'IMMEDIATE',
      crisisType: 'medical',
      assignedAt: now.add(const Duration(minutes: 5)),
    );

    final inProgressTask = VolunteerTask(
      dispatchId: 'disp-3',
      applicationId: 'app-3',
      ticketId: 'RAAH-2026-003',
      dispatchStatus: VolunteerTaskStatus.inProgress,
      workflowStatus: 'IN_PROGRESS',
      applicantName: 'Zahid Khan',
      severityLevel: 'HIGH',
      severityScore: 8.0,
      timeSensitivity: 'TODAY',
      crisisType: 'flood_relief',
      assignedAt: now.subtract(const Duration(hours: 1)),
    );

    final submittedTask = VolunteerTask(
      dispatchId: 'disp-4',
      applicationId: 'app-4',
      ticketId: 'RAAH-2026-004',
      dispatchStatus: VolunteerTaskStatus.deliverySubmitted,
      workflowStatus: 'DELIVERY_SUBMITTED',
      applicantName: 'Sara Noor',
      crisisType: 'emergency_cash',
      assignedAt: now.subtract(const Duration(hours: 2)),
    );

    final completedTask = VolunteerTask(
      dispatchId: 'disp-5',
      applicationId: 'app-5',
      ticketId: 'RAAH-2026-005',
      dispatchStatus: VolunteerTaskStatus.completed,
      workflowStatus: 'COMPLETED',
      applicantName: 'Tariq Mehmood',
      crisisType: 'education',
      assignedAt: now.subtract(const Duration(days: 1)),
    );

    test('counts and state metrics calculate accurately', () {
      final state = VolunteerHomeState(
        tasks: [
          assignedTask1,
          assignedImmediateTask,
          inProgressTask,
          submittedTask,
          completedTask,
        ],
      );

      expect(state.assignedCount, equals(2));
      expect(state.inProgressCount, equals(1));
      expect(state.waitingForVerificationCount, equals(1));
      expect(state.completedCount, equals(1));
      expect(state.totalActiveCount, equals(3));
    });

    test('nextTask prioritizes in-progress task first', () {
      final state = VolunteerHomeState(
        tasks: [
          assignedImmediateTask,
          inProgressTask,
          assignedTask1,
        ],
      );

      expect(state.nextTask?.dispatchId, equals('disp-3'));
      expect(state.nextTask?.isInProgress, isTrue);
    });

    test('nextTask prioritizes immediate time sensitivity when none in progress',
        () {
      final state = VolunteerHomeState(
        tasks: [
          assignedTask1,
          assignedImmediateTask,
        ],
      );

      expect(state.nextTask?.dispatchId, equals('disp-2'));
      expect(state.nextTask?.timeSensitivity, equals('IMMEDIATE'));
    });

    test('nextTask falls back to waiting verification if no active tasks', () {
      final state = VolunteerHomeState(
        tasks: [
          submittedTask,
          completedTask,
        ],
      );

      expect(state.nextTask?.dispatchId, equals('disp-4'));
    });
  });

  group('VolunteerHomeScreen Widget Tests', () {
    testWidgets('renders empty state when volunteer has zero tasks',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final storage = SecureTokenStorage(forceWebFallback: true);
      final fakeRepo = _FakeVolunteerTasksRepository(tasks: const []);

      final container = ProviderContainer(
        overrides: [
          tokenStorageProvider.overrideWithValue(storage),
          volunteerTasksRepositoryProvider.overrideWithValue(fakeRepo),
          notificationsRepositoryProvider.overrideWithValue(emptyNotifRepo()),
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
              child: VolunteerHomeScreen(),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();
      expect(find.byType(EmptyState), findsOneWidget);
      expect(find.text('No Tasks Assigned Yet'), findsOneWidget);
    });

    testWidgets('renders error state when loading fails', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final storage = SecureTokenStorage(forceWebFallback: true);
      final fakeRepo = _FakeVolunteerTasksRepository(shouldThrow: true);

      final container = ProviderContainer(
        overrides: [
          tokenStorageProvider.overrideWithValue(storage),
          volunteerTasksRepositoryProvider.overrideWithValue(fakeRepo),
          notificationsRepositoryProvider.overrideWithValue(emptyNotifRepo()),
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
              child: VolunteerHomeScreen(),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();
      expect(find.byType(ErrorState), findsOneWidget);
      expect(find.textContaining('Database connection error'), findsOneWidget);
    });

    testWidgets('renders summary tiles and next task hero card on success',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final storage = SecureTokenStorage(forceWebFallback: true);
      final fakeRepo = _FakeVolunteerTasksRepository(
        tasks: [
          VolunteerTask(
            dispatchId: 'disp-1',
            applicationId: 'app-1',
            ticketId: 'RAAH-2026-009',
            dispatchStatus: VolunteerTaskStatus.assigned,
            workflowStatus: 'ASSIGNED',
            applicantName: 'Zainab Bibi',
            location: 'Lyari Town, Karachi',
            severityLevel: 'CRITICAL',
            severityScore: 9.0,
            timeSensitivity: 'IMMEDIATE',
            crisisType: 'medical',
            volunteerInstruction: 'Deliver emergency oxygen & food ration.',
            assignedAt: now,
          ),
        ],
      );

      final container = ProviderContainer(
        overrides: [
          tokenStorageProvider.overrideWithValue(storage),
          volunteerTasksRepositoryProvider.overrideWithValue(fakeRepo),
          notificationsRepositoryProvider.overrideWithValue(emptyNotifRepo()),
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
              child: VolunteerHomeScreen(),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();
      expect(find.text('Assigned'), findsWidgets);
      expect(find.text('In Progress'), findsOneWidget);
      expect(find.text('Waiting Verification'), findsOneWidget);
      expect(find.text('Next Priority Task'), findsOneWidget);
      expect(find.text('#RAAH-2026-009'), findsWidgets);
      expect(find.text('Zainab Bibi'), findsWidgets);
      expect(find.text('View & Start Task'), findsOneWidget);
    });
  });
}
