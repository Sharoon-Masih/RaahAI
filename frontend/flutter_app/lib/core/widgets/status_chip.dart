import 'package:flutter/material.dart';
import '../theme/app_theme_extension.dart';

/// StatusChip strictly follows the Design System rule:
/// Always icon + text + colour, never colour alone.
class StatusChip extends StatelessWidget {
  const StatusChip({
    super.key,
    required this.status,
    this.applicantFacing = true,
    this.compact = false,
  });

  final String status;
  final bool applicantFacing;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final appTheme = context.appTheme;
    final color = appTheme.getStatusColor(status);
    final icon = appTheme.getStatusIcon(status);
    final label = appTheme.getStatusLabel(status, applicantFacing: applicantFacing);

    final hPadding = compact ? 8.0 : 12.0;
    final vPadding = compact ? 4.0 : 6.0;
    final iconSize = compact ? 13.0 : 16.0;

    return Semantics(
      label: 'Status: $label',
      container: true,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: hPadding, vertical: vPadding),
        decoration: BoxDecoration(
          color: color.withOpacity(0.12),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: color.withOpacity(0.35),
            width: 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: iconSize,
              color: color,
            ),
            SizedBox(width: compact ? 4 : 6),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: compact ? 11 : 12,
                fontWeight: FontWeight.w600,
                height: 1.1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
