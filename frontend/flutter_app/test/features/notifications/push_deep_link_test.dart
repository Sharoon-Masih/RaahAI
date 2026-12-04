import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:raahai/core/router/app_router.dart';
import 'package:raahai/core/router/app_routes.dart';
import 'package:raahai/core/storage/token_storage.dart';
import 'package:raahai/core/theme/app_theme.dart';
import 'package:raahai/features/applicant/presentation/applicant_case_detail_screen.dart';
import 'package:raahai/features/auth/application/session_controller.dart';
import 'package:raahai/features/auth/data/models/user_model.dart';
import 'package:raahai/features/notifications/application/push_message_handler.dart';
import 'package:raahai/features/notifications/application/push_payload_router.dart';
import 'package:raahai/features/notifications/presentation/in_app_push_banner.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('resolvePushDeepLink Route Table Tests (T3.3)', () {
    for (final eventType in [
      'OBJECTION_RAISED',
      'APPLICATION_APPROVED',
      'VOLUNTEER_ASSIGNED',
      'APPLICATION_REJECTED',
      'CASE_COMPLETED',
    ]) {
      test('$eventType opens /applicant/cases/:id', () {
        final payload = PushPayload.fromData({
          'event_type': eventType,
          'application_id': 'app-uuid-42',
        });
        expect(resolvePushDeepLink(payload), '/applicant/cases/app-uuid-42');
      });
    }

    for (final eventType in [
      'TASK_ASSIGNED_TO_VOLUNTEER',
      'TASK_REOPENED_FOR_VOLUNTEER',
    ]) {
      test('$eventType opens /volunteer/tasks/:dispatchId', () {
        final payload = PushPayload.fromData({
          'event_type': eventType,
          'dispatch_id': 'disp-uuid-99',
        });
        expect(resolvePushDeepLink(payload), '/volunteer/tasks/disp-uuid-99');
      });
    }

    for (final eventType in [
      'DELIVERY_SUBMITTED',
      'AI_FAILED',
    ]) {
      test('$eventType opens /reception/cases/:id', () {
        final payload = PushPayload.fromData({
          'event_type': eventType,
          'application_id': 'app-uuid-77',
        });
        expect(resolvePushDeepLink(payload), '/reception/cases/app-uuid-77');
      });
    }

    test('Unknown event falls back to /notifications', () {
      final payload = PushPayload.fromData(const {'event_type': 'OTHER'});
      expect(resolvePushDeepLink(payload), AppRoutes.notifications);
    });
  });

  group('PushMessageHandler & InAppPushBannerHost Tests (T3.3)', () {
    testWidgets('Foreground message shows InAppPushBanner and tapping opens deep link', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final storage = SecureTokenStorage(forceWebFallback: true);
      final container = ProviderContainer(
        overrides: [tokenStorageProvider.overrideWithValue(storage)],
      );
      addTearDown(container.dispose);

      await container.read(sessionControllerProvider.notifier).setSignedIn(
            user: const User(
              id: 'u-1',
              fullName: 'Ahmed Raza',
              role: UserRole.applicant,
              isActive: true,
            ),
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

      await container.read(pushMessageHandlerProvider).handleForegroundMessage(
            const RemoteMessage(
              messageId: 'm-1',
              notification: RemoteNotification(
                title: 'Objection Raised',
                body: 'Please clarify monthly income.',
              ),
              data: <String, dynamic>{
                'event_type': 'OBJECTION_RAISED',
                'application_id': 'app-777',
              },
            ),
          );
      await tester.pumpAndSettle();

      expect(find.text('Objection Raised'), findsOneWidget);
      expect(find.text('Please clarify monthly income.'), findsOneWidget);

      await tester.tap(find.text('Objection Raised'));
      await tester.pumpAndSettle();

      expect(find.byType(ApplicantCaseDetailScreen), findsOneWidget);
    });

    test('Terminated tap queues deep link until session signs in', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = SecureTokenStorage(forceWebFallback: true);
      final container = ProviderContainer(
        overrides: [tokenStorageProvider.overrideWithValue(storage)],
      );
      addTearDown(container.dispose);

      await container.read(pushMessageHandlerProvider).handleTapData({
        'event_type': 'TASK_ASSIGNED_TO_VOLUNTEER',
        'dispatch_id': 'disp-555',
      });

      expect(
        container.read(pendingPushDeepLinkProvider),
        '/volunteer/tasks/disp-555',
      );
    });
  });
}
