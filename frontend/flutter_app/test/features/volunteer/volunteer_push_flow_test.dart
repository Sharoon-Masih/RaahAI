import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:raahai/core/network/pagination_meta.dart';
import 'package:raahai/core/router/app_router.dart';
import 'package:raahai/core/storage/token_storage.dart';
import 'package:raahai/core/theme/app_theme.dart';
import 'package:raahai/features/auth/application/session_controller.dart';
import 'package:raahai/features/auth/data/models/user_model.dart';
import 'package:raahai/features/notifications/application/push_message_handler.dart';
import 'package:raahai/features/notifications/presentation/in_app_push_banner.dart';
import 'package:raahai/features/volunteer/data/models/volunteer_task_models.dart';
import 'package:raahai/features/volunteer/data/volunteer_tasks_repository.dart';
import 'package:raahai/features/volunteer/presentation/submit_proof_screen.dart';
import 'package:raahai/features/volunteer/presentation/volunteer_task_detail_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _PushTestVolunteerTasksRepository implements VolunteerTasksRepository {
  _PushTestVolunteerTasksRepository(this.task);

  final VolunteerTask task;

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
  }) async =>
      task;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final now = DateTime(2026, 12, 3, 16, 0);

  const volunteerUser = User(
    id: 'vol-1',
    fullName: 'Tariq Volunteer',
    email: 'tariq.vol@raahai.org',
    role: UserRole.volunteer,
    isActive: true,
  );

  group('Volunteer Push Flow Tests (T6.6)', () {
    testWidgets(
      'TASK_REOPENED_FOR_VOLUNTEER foreground banner tap opens detail with reason and Resubmit proof CTA (resolving application_id -> dispatch_id)',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final storage = SecureTokenStorage(forceWebFallback: true);
        final reopenedTask = VolunteerTask(
          dispatchId: 'disp-reopen-88',
          applicationId: 'app-88',
          ticketId: 'RAAH-2026-088',
          dispatchStatus: VolunteerTaskStatus.inProgress,
          workflowStatus: 'IN_PROGRESS',
          applicantName: 'Sanaullah Khan',
          location: 'Orangi Town, Karachi',
          crisisType: 'food',
          verificationNote: 'Proof photo cropped out beneficiary receipt.',
          assignedAt: now,
        );

        final fakeRepo = _PushTestVolunteerTasksRepository(reopenedTask);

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
            child: Consumer(
              builder: (context, ref, _) {
                final router = ref.watch(appRouterProvider);
                return MaterialApp.router(
                  theme: AppTheme.light,
                  routerConfig: router,
                  builder: (_, child) => InAppPushBannerHost(
                    child: child ?? const SizedBox.shrink(),
                  ),
                );
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Simulate backend push payload for TASK_REOPENED_FOR_VOLUNTEER (omits dispatch_id, sends application_id & ticket_id).
        await container.read(pushMessageHandlerProvider).handleForegroundMessage(
              const RemoteMessage(
                messageId: 'm-reopen-1',
                notification: RemoteNotification(
                  title: 'Task Reopened: RAAH-2026-088',
                  body:
                      'Reception requested follow-up: Proof photo cropped out beneficiary receipt.',
                ),
                data: <String, dynamic>{
                  'event_type': 'TASK_REOPENED_FOR_VOLUNTEER',
                  'application_id': 'app-88',
                  'ticket_id': 'RAAH-2026-088',
                  'workflow_status': 'IN_PROGRESS',
                },
              ),
            );
        await tester.pumpAndSettle();

        expect(find.text('Task Reopened: RAAH-2026-088'), findsOneWidget);

        // Tap foreground banner -> resolves app-88 -> disp-reopen-88 -> opens detail screen
        await tester.tap(find.text('Task Reopened: RAAH-2026-088'));
        await tester.pumpAndSettle();

        expect(find.byType(VolunteerTaskDetailScreen), findsOneWidget);
        expect(find.text('Reopened by Reception'), findsOneWidget);
        expect(
          find.text('Proof photo cropped out beneficiary receipt.'),
          findsOneWidget,
        );
        expect(find.text('Resubmit proof'), findsWidgets);

        // Tap Resubmit proof button -> opens SubmitProofScreen
        await tester.tap(find.text('Resubmit proof').first);
        await tester.pumpAndSettle();
        expect(find.byType(SubmitProofScreen), findsOneWidget);
        expect(find.text('Resubmit Delivery Proof'), findsOneWidget);
      },
    );

    test(
      'Terminated TASK_REOPENED_FOR_VOLUNTEER tap without dispatch_id queues payload and resolves route after login',
      () async {
        SharedPreferences.setMockInitialValues({});
        final storage = SecureTokenStorage(forceWebFallback: true);
        final assignedTask = VolunteerTask(
          dispatchId: 'disp-term-99',
          applicationId: 'app-99',
          ticketId: 'RAAH-2026-099',
          dispatchStatus: VolunteerTaskStatus.inProgress,
          workflowStatus: 'IN_PROGRESS',
          verificationNote: 'Please re-verify quantity.',
          assignedAt: now,
        );

        final container = ProviderContainer(
          overrides: [
            tokenStorageProvider.overrideWithValue(storage),
            volunteerTasksRepositoryProvider.overrideWithValue(
              _PushTestVolunteerTasksRepository(assignedTask),
            ),
          ],
        );
        addTearDown(container.dispose);

        await container.read(pushMessageHandlerProvider).handleTapData(
          <String, dynamic>{
            'event_type': 'TASK_REOPENED_FOR_VOLUNTEER',
            'application_id': 'app-99',
            'ticket_id': 'RAAH-2026-099',
          },
        );

        expect(container.read(pendingPushPayloadProvider), isNotNull);

        await container.read(sessionControllerProvider.notifier).setSignedIn(
              user: volunteerUser,
              accessToken: 'acc',
              refreshToken: 'ref',
            );

        final resolved = await container
            .read(pushMessageHandlerProvider)
            .resolveTargetRouteForSignedInUser(
              container.read(pendingPushPayloadProvider)!,
            );
        expect(resolved, equals('/volunteer/tasks/disp-term-99'));
      },
    );
  });
}
