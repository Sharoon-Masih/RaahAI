import 'package:flutter/material.dart';
import '../theme/app_theme_extension.dart';

enum AppSnackbarType { success, error, warning, info }

/// Custom floating SnackBar adhering to AppTheme tokens and icons.
class AppSnackbar {
  static void show(
    BuildContext context, {
    required String message,
    AppSnackbarType type = AppSnackbarType.info,
    Duration duration = const Duration(seconds: 4),
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    final messenger = ScaffoldMessenger.of(context);
    final appTheme = context.appTheme;

    Color bg;
    IconData icon;

    switch (type) {
      case AppSnackbarType.success:
        bg = appTheme.statusApproved;
        icon = Icons.check_circle_outline_rounded;
        break;
      case AppSnackbarType.error:
        bg = appTheme.statusObjectionRaised;
        icon = Icons.error_outline_rounded;
        break;
      case AppSnackbarType.warning:
        bg = appTheme.statusPendingReview;
        icon = Icons.warning_amber_rounded;
        break;
      case AppSnackbarType.info:
        bg = appTheme.statusSubmitted;
        icon = Icons.info_outline_rounded;
        break;
    }

    messenger.removeCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(icon, color: Colors.white, size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w500,
                  fontSize: 13,
                ),
              ),
            ),
          ],
        ),
        backgroundColor: bg,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
        duration: duration,
        action: actionLabel != null
            ? SnackBarAction(
                label: actionLabel,
                textColor: Colors.white,
                onPressed: onAction ?? () {},
              )
            : null,
      ),
    );
  }

  static void showSuccess(BuildContext context, String message) =>
      show(context, message: message, type: AppSnackbarType.success);

  static void showError(BuildContext context, String message) =>
      show(context, message: message, type: AppSnackbarType.error);

  static void showWarning(BuildContext context, String message) =>
      show(context, message: message, type: AppSnackbarType.warning);

  static void showInfo(BuildContext context, String message) =>
      show(context, message: message, type: AppSnackbarType.info);
}
