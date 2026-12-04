import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../theme/app_theme_extension.dart';
import '../widgets/app_button.dart';
import '../widgets/section_header.dart';
import 'app_routes.dart';

/// Skeleton placeholder screen displayed for each route during T1.4,
/// clearly presenting the active route path and required role.
class RoutePlaceholderPage extends StatelessWidget {
  const RoutePlaceholderPage({
    super.key,
    required this.screenName,
    required this.path,
    required this.requiredRole,
  });

  final String screenName;
  final String path;
  final String requiredRole;

  static const List<({String label, String route})> _quickRoutes = [
    (label: 'Splash', route: AppRoutes.splash),
    (label: 'Login', route: AppRoutes.login),
    (label: 'Register', route: AppRoutes.register),
    (label: 'Applicant Home', route: AppRoutes.applicantHome),
    (label: 'Applicant Apply', route: AppRoutes.applicantApply),
    (label: 'Applicant Cases', route: AppRoutes.applicantCases),
    (label: 'Applicant Case #42', route: '/applicant/cases/42'),
    (label: 'Resubmit #42', route: '/applicant/cases/42/resubmit'),
    (label: 'Volunteer Home', route: AppRoutes.volunteerHome),
    (label: 'Volunteer Tasks', route: AppRoutes.volunteerTasks),
    (label: 'Volunteer Task #9', route: '/volunteer/tasks/9'),
    (label: 'Submit Proof #9', route: '/volunteer/tasks/9/submit'),
    (label: 'Reception Dashboard', route: AppRoutes.receptionDashboard),
    (label: 'Reception Queue', route: AppRoutes.receptionCases),
    (label: 'Walk-in Case', route: AppRoutes.receptionCasesNew),
    (label: 'Reception Case #42', route: '/reception/cases/42'),
    (label: 'Volunteers List', route: AppRoutes.receptionVolunteers),
    (label: 'New Volunteer', route: AppRoutes.receptionVolunteersNew),
    (label: 'Volunteer #7', route: '/reception/volunteers/7'),
    (label: 'Admin Users', route: AppRoutes.adminUsers),
    (label: 'New Staff', route: AppRoutes.adminStaffNew),
    (label: 'Notifications', route: AppRoutes.notifications),
    (label: 'Profile', route: AppRoutes.profile),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(screenName),
        actions: [
          if (kDebugMode)
            TextButton.icon(
              onPressed: () => context.go(AppRoutes.devGallery),
              icon: const Icon(Icons.widgets_outlined, size: 18),
              label: const Text('Gallery'),
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: appTheme.borderColor),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.primary.withOpacity(0.12),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              Icons.route_rounded,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  screenName,
                                  style: theme.textTheme.headlineSmall,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Route Placeholder (T1.4)',
                                  style: theme.textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      _MetaRow(label: 'Path', value: path),
                      const SizedBox(height: 8),
                      _MetaRow(label: 'Required Role', value: requiredRole),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                const SectionHeader(
                  title: 'Router Skeleton Navigation',
                  subtitle: 'Verify all registered routes and unknown 404 handling',
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final item in _quickRoutes)
                      AppButton(
                        label: item.label,
                        fullWidth: false,
                        height: 40,
                        variant: path == item.route
                            ? AppButtonVariant.gradientPrimary
                            : AppButtonVariant.tonal,
                        onPressed: () => context.go(item.route),
                      ),
                    AppButton(
                      label: 'Test 404 (/unknown)',
                      fullWidth: false,
                      height: 40,
                      variant: AppButtonVariant.danger,
                      onPressed: () => context.go('/unknown-route-test'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MetaRow extends StatelessWidget {
  const _MetaRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 120,
          child: Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Expanded(
          child: SelectableText(
            value,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}
