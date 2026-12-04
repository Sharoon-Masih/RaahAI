import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/admin/presentation/admin_users_screen.dart';
import '../../features/admin/presentation/create_staff_screen.dart';
import '../../features/applicant/presentation/applicant_apply_screen.dart';
import '../../features/applicant/presentation/applicant_case_detail_screen.dart';
import '../../features/applicant/presentation/applicant_home_screen.dart';
import '../../features/applicant/presentation/applicant_resubmit_screen.dart';
import '../../features/applicant/presentation/my_applications_screen.dart';
import '../../features/auth/application/session_controller.dart';
import '../../features/auth/data/models/user_model.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/auth/presentation/register_screen.dart';
import '../../features/auth/presentation/splash_screen.dart';
import '../../features/dev/gallery_screen.dart';
import '../../features/notifications/application/notifications_controller.dart';
import '../../features/notifications/presentation/notifications_screen.dart';
import '../../features/profile/presentation/profile_screen.dart';
import '../../features/reception/presentation/reception_case_detail_screen.dart';
import '../../features/reception/presentation/reception_case_queue_screen.dart';
import '../../features/reception/presentation/reception_dashboard_screen.dart';
import '../../features/reception/presentation/reception_walk_in_screen.dart';
import '../../features/reception/presentation/volunteers_screen.dart';
import '../../features/reception/presentation/create_volunteer_screen.dart';
import '../../features/reception/presentation/volunteer_detail_screen.dart';
import '../../features/volunteer/presentation/submit_proof_screen.dart';
import '../../features/volunteer/presentation/volunteer_home_screen.dart';
import '../../features/volunteer/presentation/volunteer_task_detail_screen.dart';
import '../../features/volunteer/presentation/volunteer_tasks_screen.dart';
import '../widgets/app_button.dart';
import '../widgets/role_shells.dart';
import 'app_routes.dart';
import 'not_found_page.dart';
import 'route_transitions.dart';

/// Tracks the active shell role for shared routes (`/notifications`, `/profile`)
/// and distinguishes Reception vs Admin when navigating `/reception/*`.
final shellRoleProvider = StateProvider<ShellRole>((ref) => ShellRole.applicant);

/// Resolves the effective [ShellRole] for a route [path].
ShellRole resolveShellRoleForPath(String path, ShellRole currentRole) {
  if (path.startsWith('/applicant')) return ShellRole.applicant;
  if (path.startsWith('/volunteer')) return ShellRole.volunteer;
  if (path.startsWith('/admin')) return ShellRole.admin;
  if (path.startsWith('/reception')) {
    return currentRole == ShellRole.admin ? ShellRole.admin : ShellRole.reception;
  }
  return currentRole;
}

ShellRole _shellRoleFromUserRole(UserRole role) {
  switch (role) {
    case UserRole.applicant:
      return ShellRole.applicant;
    case UserRole.volunteer:
      return ShellRole.volunteer;
    case UserRole.reception:
      return ShellRole.reception;
    case UserRole.admin:
      return ShellRole.admin;
  }
}

/// Pure RBAC redirect guard implementing Section 4 rules.
/// Returns `null` when navigation is permitted, or the target redirect path.
String? guardRedirect({
  required SessionState session,
  required String location,
  bool hasRouteError = false,
}) {
  // Always let unknown paths render the styled 404 page.
  if (hasRouteError) return null;

  // Debug component gallery is always accessible in debug builds.
  if (kDebugMode && location == AppRoutes.devGallery) {
    return null;
  }

  final isPublicAuthRoute = location == AppRoutes.login ||
      location == AppRoutes.register ||
      location == AppRoutes.publicApply;

  switch (session.status) {
    case AuthStatus.unknown:
      if (location == AppRoutes.splash || isPublicAuthRoute) {
        return null;
      }
      return AppRoutes.splash;

    case AuthStatus.signedOut:
      if (isPublicAuthRoute) {
        return null;
      }
      return AppRoutes.login;

    case AuthStatus.signedIn:
      final role = session.role;
      if (role == null) return AppRoutes.login;
      final roleHome = AppRoutes.homeForRole(role);

      if (location == AppRoutes.publicApply) {
        return role == UserRole.applicant ? AppRoutes.applicantApply : roleHome;
      }

      // Signed in on auth or root/splash routes goes straight to role home.
      if (isPublicAuthRoute ||
          location == AppRoutes.splash ||
          location == AppRoutes.root) {
        return roleHome;
      }

      // Shared signed-in screens are permitted for every authenticated role.
      if (location == AppRoutes.notifications ||
          location == AppRoutes.profile) {
        return null;
      }

      // Role prefix enforcement.
      if (location.startsWith('/applicant') && role != UserRole.applicant) {
        return roleHome;
      }
      if (location.startsWith('/volunteer') && role != UserRole.volunteer) {
        return roleHome;
      }
      if (location.startsWith('/reception') &&
          role != UserRole.reception &&
          role != UserRole.admin) {
        return roleHome;
      }
      if (location.startsWith('/admin') && role != UserRole.admin) {
        return roleHome;
      }

      return null;
  }
}

/// [ChangeNotifier] bridge notifying [GoRouter] whenever [sessionControllerProvider] changes.
class SessionRouterRefreshListenable extends ChangeNotifier {
  SessionRouterRefreshListenable(Ref ref) {
    _subscription = ref.listen<SessionState>(
      sessionControllerProvider,
      (_, __) => notifyListeners(),
    );
  }

  late final ProviderSubscription<SessionState> _subscription;

  @override
  void dispose() {
    _subscription.close();
    super.dispose();
  }
}

/// Root GoRouter configuration provider wired with RBAC guards and session listener.
final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshListenable = SessionRouterRefreshListenable(ref);
  ref.onDispose(refreshListenable.dispose);

  return createAppRouter(
    refreshListenable: refreshListenable,
    redirect: (context, state) => guardRedirect(
      session: ref.read(sessionControllerProvider),
      location: state.uri.path,
      hasRouteError: state.error != null,
    ),
  );
});

/// Builds a configured [GoRouter] instance (extracted for unit & widget testing).
GoRouter createAppRouter({
  String initialLocation = AppRoutes.splash,
  Listenable? refreshListenable,
  GoRouterRedirect? redirect,
}) {
  return GoRouter(
    initialLocation: initialLocation,
    debugLogDiagnostics: kDebugMode,
    refreshListenable: refreshListenable,
    redirect: redirect,
    errorPageBuilder: (context, state) => buildFadeThroughPage(
      state: state,
      child: NotFoundPage(attemptedPath: state.uri.toString()),
    ),
    routes: [
      GoRoute(
        path: AppRoutes.root,
        redirect: (_, __) => AppRoutes.splash,
      ),
      GoRoute(
        path: AppRoutes.splash,
        pageBuilder: (context, state) => buildFadeThroughPage(
          state: state,
          child: const SplashScreen(),
        ),
      ),
      GoRoute(
        path: AppRoutes.login,
        pageBuilder: (context, state) => buildFadeThroughPage(
          state: state,
          child: const LoginScreen(),
        ),
      ),
      GoRoute(
        path: AppRoutes.register,
        pageBuilder: (context, state) => buildFadeThroughPage(
          state: state,
          child: const RegisterScreen(),
        ),
      ),
      GoRoute(
        path: AppRoutes.publicApply,
        pageBuilder: (context, state) => buildFadeThroughPage(
          state: state,
          child: const ApplicantApplyScreen(isPublicMode: true),
        ),
      ),

      // Signed-in role-guarded shell wrapper
      ShellRoute(
        builder: (context, state, child) {
          return _RoleShellHost(
            location: state.uri.path,
            child: child,
          );
        },
        routes: [
          // Applicant routes
          GoRoute(
            path: AppRoutes.applicantHome,
            pageBuilder: (context, state) => buildFadeThroughPage(
              state: state,
              child: const ApplicantHomeScreen(),
            ),
          ),
          GoRoute(
            path: AppRoutes.applicantApply,
            pageBuilder: (context, state) => buildFadeThroughPage(
              state: state,
              child: const ApplicantApplyScreen(),
            ),
          ),
          GoRoute(
            path: AppRoutes.applicantCases,
            pageBuilder: (context, state) => buildFadeThroughPage(
              state: state,
              child: const MyApplicationsScreen(),
            ),
          ),
          GoRoute(
            path: AppRoutes.applicantCaseDetail,
            pageBuilder: (context, state) => buildFadeThroughPage(
              state: state,
              child: ApplicantCaseDetailScreen(
                applicationId: state.pathParameters['id'] ?? '',
              ),
            ),
          ),
          GoRoute(
            path: AppRoutes.applicantCaseResubmit,
            pageBuilder: (context, state) => buildFadeThroughPage(
              state: state,
              child: ApplicantResubmitScreen(
                applicationId: state.pathParameters['id'] ?? '',
              ),
            ),
          ),

          // Volunteer routes
          GoRoute(
            path: AppRoutes.volunteerHome,
            pageBuilder: (context, state) => buildFadeThroughPage(
              state: state,
              child: const VolunteerHomeScreen(),
            ),
          ),
          GoRoute(
            path: AppRoutes.volunteerTasks,
            pageBuilder: (context, state) => buildFadeThroughPage(
              state: state,
              child: VolunteerTasksScreen(
                initialStatus: state.uri.queryParameters['status'],
              ),
            ),
          ),
          GoRoute(
            path: AppRoutes.volunteerTaskDetail,
            pageBuilder: (context, state) {
              final dispatchId = state.pathParameters['dispatchId'] ?? '';
              return buildFadeThroughPage(
                state: state,
                child: VolunteerTaskDetailScreen(dispatchId: dispatchId),
              );
            },
          ),
          GoRoute(
            path: AppRoutes.volunteerTaskSubmit,
            pageBuilder: (context, state) {
              final dispatchId = state.pathParameters['dispatchId'] ?? '';
              return buildFadeThroughPage(
                state: state,
                child: SubmitProofScreen(dispatchId: dispatchId),
              );
            },
          ),

          // Reception & Admin routes (static /new routes registered before /:id)
          GoRoute(
            path: AppRoutes.receptionDashboard,
            pageBuilder: (context, state) => buildFadeThroughPage(
              state: state,
              child: const ReceptionDashboardScreen(),
            ),
          ),
          GoRoute(
            path: AppRoutes.receptionCases,
            pageBuilder: (context, state) => buildFadeThroughPage(
              state: state,
              child: const ReceptionCaseQueueScreen(),
            ),
          ),
          GoRoute(
            path: AppRoutes.receptionCasesNew,
            pageBuilder: (context, state) => buildFadeThroughPage(
              state: state,
              child: const ReceptionWalkInScreen(),
            ),
          ),
          GoRoute(
            path: AppRoutes.receptionCaseDetail,
            pageBuilder: (context, state) => buildFadeThroughPage(
              state: state,
              child: ReceptionCaseDetailScreen(
                applicationId: state.pathParameters['id'] ?? '',
              ),
            ),
          ),
          GoRoute(
            path: AppRoutes.receptionVolunteers,
            pageBuilder: (context, state) => buildFadeThroughPage(
              state: state,
              child: const VolunteersScreen(),
            ),
          ),
          GoRoute(
            path: AppRoutes.receptionVolunteersNew,
            pageBuilder: (context, state) => buildFadeThroughPage(
              state: state,
              child: const CreateVolunteerScreen(),
            ),
          ),
          GoRoute(
            path: AppRoutes.receptionVolunteerDetail,
            pageBuilder: (context, state) => buildFadeThroughPage(
              state: state,
              child: VolunteerDetailScreen(
                volunteerId: state.pathParameters['id'] ?? '',
              ),
            ),
          ),

          // Admin-only routes
          GoRoute(
            path: AppRoutes.adminUsers,
            pageBuilder: (context, state) => buildFadeThroughPage(
              state: state,
              child: const AdminUsersScreen(),
            ),
          ),
          GoRoute(
            path: AppRoutes.adminStaffNew,
            pageBuilder: (context, state) => buildFadeThroughPage(
              state: state,
              child: const CreateStaffScreen(),
            ),
          ),

          // Shared signed-in routes
          GoRoute(
            path: AppRoutes.notifications,
            pageBuilder: (context, state) => buildFadeThroughPage(
              state: state,
              child: const NotificationsScreen(),
            ),
          ),
          GoRoute(
            path: AppRoutes.profile,
            pageBuilder: (context, state) => buildFadeThroughPage(
              state: state,
              child: const ProfileScreen(),
            ),
          ),
        ],
      ),

      // Debug-only component gallery
      if (kDebugMode)
        GoRoute(
          path: AppRoutes.devGallery,
          pageBuilder: (context, state) => buildFadeThroughPage(
            state: state,
            child: const GalleryScreen(),
          ),
        ),
    ],
  );
}

class _RoleShellHost extends ConsumerWidget {
  const _RoleShellHost({
    required this.location,
    required this.child,
  });

  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionControllerProvider);
    final storedRole = ref.watch(shellRoleProvider);
    final activeRole = session.isSignedIn && session.role != null
        ? _shellRoleFromUserRole(session.role!)
        : resolveShellRoleForPath(location, storedRole);

    if (activeRole != storedRole) {
      Future.microtask(() {
        ref.read(shellRoleProvider.notifier).state = activeRole;
      });
    }

    final destinations = destinationsForRole(activeRole);
    final selectedIndex = matchDestinationIndex(destinations, location);
    final unreadCount = ref.watch(unreadNotificationsCountProvider);

    void onSelect(int index) {
      final targetRoute = destinations[index].route;
      if (location != targetRoute) {
        context.go(targetRoute);
      }
    }

    switch (activeRole) {
      case ShellRole.applicant:
      case ShellRole.volunteer:
        return FloatingPillShell(
          destinations: destinations,
          selectedIndex: selectedIndex,
          onSelectDestination: onSelect,
          unreadAlertsCount: unreadCount,
          child: child,
        );
      case ShellRole.reception:
      case ShellRole.admin:
        return AdaptiveStaffShell(
          role: activeRole,
          destinations: destinations,
          selectedIndex: selectedIndex,
          onSelectDestination: onSelect,
          unreadAlertsCount: unreadCount,
          sidebarAction: AppButton(
            label: 'New walk-in case',
            icon: Icons.add_rounded,
            height: 44,
            onPressed: () => context.go(AppRoutes.receptionCasesNew),
          ),
          railAction: IconButton.filledTonal(
            tooltip: 'New walk-in case',
            onPressed: () => context.go(AppRoutes.receptionCasesNew),
            icon: const Icon(Icons.add_rounded),
          ),
          child: child,
        );
    }
  }
}
