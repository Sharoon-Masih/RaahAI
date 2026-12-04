import 'package:go_router/go_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:raahai/core/router/app_router.dart';
import 'package:raahai/core/router/app_routes.dart';
import 'package:raahai/core/storage/token_storage.dart';
import 'package:raahai/core/theme/app_theme.dart';
import 'package:raahai/features/auth/application/session_controller.dart';
import 'package:raahai/features/auth/data/models/user_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  User makeUser(UserRole role) => User(
        id: 'u-${role.name}',
        fullName: 'Test ${role.displayName}',
        email: '${role.name}@raahai.org',
        role: role,
        isActive: true,
      );

  group('guardRedirect Unit Tests (T2.8)', () {
    test('Signed out redirects protected routes to /login, allows /login and /register', () {
      const signedOut = SessionState(status: AuthStatus.signedOut);

      expect(
        guardRedirect(session: signedOut, location: AppRoutes.login),
        isNull,
      );
      expect(
        guardRedirect(session: signedOut, location: AppRoutes.register),
        isNull,
      );
      expect(
        guardRedirect(session: signedOut, location: AppRoutes.applicantHome),
        AppRoutes.login,
      );
      expect(
        guardRedirect(session: signedOut, location: AppRoutes.receptionDashboard),
        AppRoutes.login,
      );
      expect(
        guardRedirect(session: signedOut, location: AppRoutes.notifications),
        AppRoutes.login,
      );
    });

    test('Signed in on /login or /register redirects to role home', () {
      for (final role in UserRole.values) {
        final session = SessionState(
          status: AuthStatus.signedIn,
          user: makeUser(role),
        );
        expect(
          guardRedirect(session: session, location: AppRoutes.login),
          AppRoutes.homeForRole(role),
        );
        expect(
          guardRedirect(session: session, location: AppRoutes.register),
          AppRoutes.homeForRole(role),
        );
      }
    });

    test('Applicant opening /reception/dashboard redirects to /applicant/home', () {
      final applicantSession = SessionState(
        status: AuthStatus.signedIn,
        user: makeUser(UserRole.applicant),
      );
      expect(
        guardRedirect(
          session: applicantSession,
          location: AppRoutes.receptionDashboard,
        ),
        AppRoutes.applicantHome,
      );
      expect(
        guardRedirect(
          session: applicantSession,
          location: AppRoutes.adminUsers,
        ),
        AppRoutes.applicantHome,
      );
      expect(
        guardRedirect(
          session: applicantSession,
          location: AppRoutes.volunteerTasks,
        ),
        AppRoutes.applicantHome,
      );
      expect(
        guardRedirect(
          session: applicantSession,
          location: AppRoutes.notifications,
        ),
        isNull,
      );
    });

    test('Reception opening /admin/users redirects to /reception/dashboard, allows /reception/*', () {
      final receptionSession = SessionState(
        status: AuthStatus.signedIn,
        user: makeUser(UserRole.reception),
      );
      expect(
        guardRedirect(
          session: receptionSession,
          location: AppRoutes.adminUsers,
        ),
        AppRoutes.receptionDashboard,
      );
      expect(
        guardRedirect(
          session: receptionSession,
          location: AppRoutes.receptionCases,
        ),
        isNull,
      );
    });

    test('Admin can open both /reception/* and /admin/* routes', () {
      final adminSession = SessionState(
        status: AuthStatus.signedIn,
        user: makeUser(UserRole.admin),
      );
      expect(
        guardRedirect(
          session: adminSession,
          location: AppRoutes.receptionDashboard,
        ),
        isNull,
      );
      expect(
        guardRedirect(
          session: adminSession,
          location: AppRoutes.adminUsers,
        ),
        isNull,
      );
      expect(
        guardRedirect(
          session: adminSession,
          location: AppRoutes.applicantHome,
        ),
        AppRoutes.receptionDashboard,
      );
    });
  });

  group('Router Guard Integration Widget Test (T2.8)', () {
    testWidgets('Applicant navigating to /reception/dashboard lands on /applicant/home', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final storage = SecureTokenStorage(forceWebFallback: true);
      final controller = SessionController(storage);
      await controller.setSignedIn(
        user: makeUser(UserRole.applicant),
        accessToken: 'acc',
        refreshToken: 'ref',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            tokenStorageProvider.overrideWithValue(storage),
            sessionControllerProvider.overrideWith((_) => controller),
          ],
          child: Consumer(
            builder: (context, ref, _) {
              final router = ref.watch(appRouterProvider);
              WidgetsBinding.instance.addPostFrameCallback((_) {
                router.go(AppRoutes.receptionDashboard);
              });
              return MaterialApp.router(
                theme: AppTheme.light,
                routerConfig: router,
              );
            },
          ),
        ),
      );

      await tester.pumpAndSettle();
      expect(GoRouter.of(tester.element(find.byType(Navigator).first)).routeInformationProvider.value.uri.path, AppRoutes.applicantHome);
    });
  });
}
