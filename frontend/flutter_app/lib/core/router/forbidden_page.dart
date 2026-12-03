import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../theme/app_theme_extension.dart';
import '../widgets/app_button.dart';
import 'app_routes.dart';

/// Styled 403 Forbidden page shown when an authenticated user attempts to access
/// an unauthorized resource or role endpoint.
class ForbiddenPage extends StatelessWidget {
  const ForbiddenPage({
    super.key,
    this.attemptedPath,
    this.userRole,
  });

  final String? attemptedPath;
  final String? userRole;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;

    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Container(
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: appTheme.borderColor),
                boxShadow: appTheme.cardShadow,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      color: appTheme.statusRejected.withOpacity(0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.lock_person_rounded,
                      size: 36,
                      color: appTheme.statusRejected,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    '403 — Access Denied',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    attemptedPath != null
                        ? 'Your role ($userRole) is not authorized to access "$attemptedPath".'
                        : 'You do not have permission to view or manage this humanitarian resource.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.textTheme.bodySmall?.color,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),
                  AppButton(
                    label: 'Return to Dashboard',
                    icon: Icons.dashboard_rounded,
                    onPressed: () => context.go(AppRoutes.root),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
