import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../theme/app_theme_extension.dart';
import '../widgets/app_button.dart';
import 'app_routes.dart';

/// Styled 404 Not Found page shown when navigating to an unknown route.
class NotFoundPage extends StatelessWidget {
  const NotFoundPage({
    super.key,
    required this.attemptedPath,
  });

  final String attemptedPath;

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
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      color: appTheme.statusObjectionRaised.withOpacity(0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.explore_off_rounded,
                      size: 36,
                      color: appTheme.statusObjectionRaised,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    '404 — Page Not Found',
                    style: theme.textTheme.headlineSmall,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'The requested path "$attemptedPath" does not exist or has moved.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.textTheme.bodySmall?.color,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),
                  AppButton(
                    label: 'Go Home',
                    icon: Icons.home_rounded,
                    onPressed: () => context.go(AppRoutes.splash),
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
