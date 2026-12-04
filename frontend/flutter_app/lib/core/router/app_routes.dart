import '../../features/auth/data/models/user_model.dart';

/// Route path constants matching Build Plan Section 4.
abstract final class AppRoutes {
  static const String root = '/';
  static const String splash = '/splash';
  static const String login = '/login';
  static const String register = '/register';
  static const String publicApply = '/apply';

  // Applicant routes
  static const String applicantHome = '/applicant/home';
  static const String applicantApply = '/applicant/apply';
  static const String applicantCases = '/applicant/cases';
  static const String applicantCaseDetail = '/applicant/cases/:id';
  static const String applicantCaseResubmit = '/applicant/cases/:id/resubmit';

  static String applicantCaseDetailPath(String id) => '/applicant/cases/$id';
  static String applicantCaseResubmitPath(String id) =>
      '/applicant/cases/$id/resubmit';

  // Volunteer routes
  static const String volunteerHome = '/volunteer/home';
  static const String volunteerTasks = '/volunteer/tasks';
  static const String volunteerTaskDetail = '/volunteer/tasks/:dispatchId';
  static const String volunteerTaskSubmit =
      '/volunteer/tasks/:dispatchId/submit';

  static String volunteerTaskDetailPath(String dispatchId) =>
      '/volunteer/tasks/$dispatchId';
  static String volunteerTaskSubmitPath(String dispatchId) =>
      '/volunteer/tasks/$dispatchId/submit';

  // Reception & Admin routes
  static const String receptionDashboard = '/reception/dashboard';
  static const String receptionCases = '/reception/cases';
  static const String receptionCasesNew = '/reception/cases/new';
  static const String receptionCaseDetail = '/reception/cases/:id';
  static const String receptionVolunteers = '/reception/volunteers';
  static const String receptionVolunteersNew = '/reception/volunteers/new';
  static const String receptionVolunteerDetail = '/reception/volunteers/:id';

  static String receptionCaseDetailPath(String id) => '/reception/cases/$id';
  static String receptionVolunteerDetailPath(String id) =>
      '/reception/volunteers/$id';

  // Admin-only routes
  static const String adminUsers = '/admin/users';
  static const String adminStaffNew = '/admin/staff/new';

  // Shared signed-in routes
  static const String notifications = '/notifications';
  static const String profile = '/profile';
  static const String forbidden = '/403';

  // Debug-only gallery route
  static const String devGallery = '/dev/gallery';

  /// Returns the canonical home route for a given authenticated [UserRole].
  static String homeForRole(UserRole role) {
    switch (role) {
      case UserRole.applicant:
        return applicantHome;
      case UserRole.volunteer:
        return volunteerHome;
      case UserRole.reception:
      case UserRole.admin:
        return receptionDashboard;
    }
  }
}
