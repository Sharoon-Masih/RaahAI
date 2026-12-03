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
import 'package:raahai/features/volunteer/application/volunteer_tasks_controller.dart';
import 'package:raahai/features/volunteer/data/models/volunteer_task_models.dart';
import 'package:raahai/features/volunteer/data/volunteer_tasks_repository.dart';
import 'package:raahai/features/volunteer/presentation/volunteer_tasks_screen.dart';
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

class _CapturingVolunteerTasksRepository implements VolunteerTasksRepository {
  _CapturingVolunteerTasksRepository({
    this.tasks = const [],
    this.shouldThrow = false,
  });

  final List<VolunteerTask> tasks;
  final bool shouldThrow;
  final List<VolunteerTaskListFilter> capturedFilters = [];

  @override
  Future<VolunteerTaskListPage> listMyTasks({
    VolunteerTaskListFilter filter = const VolunteerTaskListFilter(),
  }) async {
    capturedFilters.add(filter);
    if (shouldThrow) {
      throw const ServerException(
        message: 'Connection failed',
        statusCode: 500,
      );
    }
    final filtered = filter.status == null
        ? tasks
        : tasks.where((t) => t.dispatchStatus == filter.status).toList();
    return VolunteerTaskListPage(
      data: filtered,
      pagination: PaginationMeta(
        totalRecords: filtered.length,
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

  final now = DateTime(2026, 12, 3, 15, 0);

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
              'unread_count': 0,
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

  group('VolunteerTaskTab status param mapping', () {
    test('maps every tab to the exact backend status query param', () {
      expect(
        VolunteerTaskTab.assigned.toStatus(),
        equals(VolunteerTaskStatus.assigned),
      );
      expect(
        VolunteerTaskTab.inProgress.toStatus(),
        equals(VolunteerTaskStatus.inProgress),
      );
      expect(
        VolunteerTaskTab.submitted.toStatus(),
        equals(VolunteerTaskStatus.deliverySubmitted),
      );
      expect(VolunteerTaskTab.all.toStatus(), isNull);
    });

    test('parses query parameters cleanly', () {
      expect(
        VolunteerTaskTab.fromQueryParam('ASSIGNED'),
        equals(VolunteerTaskTab.assigned),
      );
      expect(
        VolunteerTaskTab.fromQueryParam('IN_PROGRESS'),
        equals(VolunteerTaskTab.inProgress),
      );
      expect(
        VolunteerTaskTab.fromQueryParam('DELIVERY_SUBMITTED'),
        equals(VolunteerTaskTab.submitted),
      );
      expect(
        VolunteerTaskTab.fromQueryParam('ALL'),
        equals(VolunteerTaskTab.all),
      );
    });
  });

  group('VolunteerTasksScreen Widget Tests', () {
    testWidgets('renders cards with applicant first name, area, and status',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final storage = SecureTokenStorage(forceWebFallback: true);
      final fakeRepo = _CapturingVolunteerTasksRepository(
        tasks: [
          VolunteerTask(
            dispatchId: 'disp-1',
            applicationId: 'app-1',
            ticketId: 'RAAH-2026-011',
            dispatchStatus: VolunteerTaskStatus.assigned,
            workflowStatus: 'ASSIGNED',
            applicantName: 'Zainab Bibi',
            location: 'Lyari Sector 4, Karachi',
            crisisType: 'food',
            severityLevel: 'HIGH',
            assignedAt: now,
          ),
          VolunteerTask(
            dispatchId: 'disp-2',
            applicationId: 'app-2',
            ticketId: 'RAAH-2026-012',
            dispatchStatus: VolunteerTaskStatus.inProgress,
            workflowStatus: 'IN_PROGRESS',
            applicantName: 'Kamran Khan',
            location: 'Korangi No 5, Karachi',
            crisisType: 'medical',
            severityLevel: 'CRITICAL',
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
              child: VolunteerTasksScreen(),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Default tab is Assigned
      expect(fakeRepo.capturedFilters.last.status,
          equals(VolunteerTaskStatus.assigned));
      expect(find.text('Zainab'), findsOneWidget);
      expect(find.text('Lyari Sector 4, Karachi'), findsOneWidget);
      expect(find.text('Kamran'), findsNothing);

      // Switch to In progress tab
      await tester.tap(find.text('In progress'));
      await tester.pumpAndSettle();
      expect(fakeRepo.capturedFilters.last.status,
          equals(VolunteerTaskStatus.inProgress));
      expect(find.text('Kamran'), findsOneWidget);

      // Switch to All tab
      await tester.tap(find.text('All'));
      await tester.pumpAndSettle();
      expect(fakeRepo.capturedFilters.last.status, isNull);
      expect(find.text('Zainab'), findsOneWidget);
      expect(find.text('Kamran'), findsOneWidget);
    });

    testWidgets('renders empty state when tab has zero tasks', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final storage = SecureTokenStorage(forceWebFallback: true);
      final fakeRepo = _CapturingVolunteerTasksRepository(tasks: const []);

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
              child: VolunteerTasksScreen(),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();
      expect(find.byType(EmptyState), findsOneWidget);
      expect(find.text('No assigned tasks'), findsOneWidget);
    });

    testWidgets('renders error state on failure', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final storage = SecureTokenStorage(forceWebFallback: true);
      final fakeRepo = _CapturingVolunteerTasksRepository(shouldThrow: true);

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
              child: VolunteerTasksScreen(),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();
      expect(find.byType(ErrorState), findsOneWidget);
      expect(find.textContaining('Connection failed'), findsOneWidget);
    });
  });
}
