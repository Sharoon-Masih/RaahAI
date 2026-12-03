import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:raahai/core/router/app_router.dart';
import 'package:raahai/core/router/app_routes.dart';
import 'package:raahai/core/router/not_found_page.dart';
import 'package:raahai/core/theme/app_theme.dart';
import 'package:raahai/features/auth/presentation/splash_screen.dart';

void main() {
  group('AppRouter Skeleton Tests', () {
    final testCases = <({String path, String screenName, String role})>[
      (path: AppRoutes.volunteerHome, screenName: 'Home', role: 'VOLUNTEER'),
      (
        path: AppRoutes.volunteerTasks,
        screenName: 'Task list',
        role: 'VOLUNTEER',
      ),
      (
        path: AppRoutes.volunteerTaskDetailPath('99'),
        screenName: 'Task detail',
        role: 'VOLUNTEER',
      ),
      (
        path: AppRoutes.volunteerTaskSubmitPath('99'),
        screenName: 'Submit proof',
        role: 'VOLUNTEER',
      ),
      (
        path: AppRoutes.receptionDashboard,
        screenName: 'Dashboard',
        role: 'RECEPTION, ADMIN',
      ),
      (
        path: AppRoutes.receptionCases,
        screenName: 'Queue',
        role: 'RECEPTION, ADMIN',
      ),
      (
        path: AppRoutes.receptionCasesNew,
        screenName: 'Walk-in form',
        role: 'RECEPTION, ADMIN',
      ),
      (
        path: AppRoutes.receptionCaseDetailPath('555'),
        screenName: 'Case detail and actions',
        role: 'RECEPTION, ADMIN',
      ),
      (
        path: AppRoutes.receptionVolunteers,
        screenName: 'Volunteer management',
        role: 'RECEPTION, ADMIN',
      ),
      (
        path: AppRoutes.receptionVolunteersNew,
        screenName: 'Volunteer management (Create)',
        role: 'RECEPTION, ADMIN',
      ),
      (
        path: AppRoutes.receptionVolunteerDetailPath('7'),
        screenName: 'Volunteer management (Detail)',
        role: 'RECEPTION, ADMIN',
      ),
      (path: AppRoutes.adminUsers, screenName: 'User and staff admin', role: 'ADMIN'),
      (
        path: AppRoutes.adminStaffNew,
        screenName: 'User and staff admin (Create staff)',
        role: 'ADMIN',
      ),
    ];

    for (final tc in testCases) {
      testWidgets('Route ${tc.path} renders placeholder for ${tc.role}',
          (tester) async {
        final router = createAppRouter(initialLocation: tc.path);
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp.router(
              theme: AppTheme.light,
              routerConfig: router,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text(tc.screenName), findsWidgets);
        expect(find.text(tc.path), findsOneWidget);
        expect(find.text(tc.role), findsOneWidget);
      });
    }

    testWidgets('Unknown path renders styled NotFoundPage (404)',
        (tester) async {
      final router = createAppRouter(initialLocation: '/does/not/exist');
      await tester.pumpWidget(
        MaterialApp.router(
          theme: AppTheme.light,
          routerConfig: router,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(NotFoundPage), findsOneWidget);
      expect(find.text('404 — Page Not Found'), findsOneWidget);
      expect(find.text('Go Home'), findsOneWidget);

      await tester.tap(find.text('Go Home'));
      await tester.pumpAndSettle();
      expect(find.byType(SplashScreen), findsOneWidget);
    });
  });
}
