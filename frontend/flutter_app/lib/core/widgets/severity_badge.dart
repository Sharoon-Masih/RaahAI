import 'package:flutter/material.dart';
import '../theme/app_theme_extension.dart';

/// SeverityBadge displaying Low, Medium, High, or Critical urgency with icon and color.
class SeverityBadge extends StatelessWidget {
  const SeverityBadge({
    super.key,
    required this.severity,
    this.compact = false,
  });

  final String severity;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final appTheme = context.appTheme;
    final color = appTheme.getSeverityColor(severity);
    final icon = appTheme.getSeverityIcon(severity);
    final label = severity.toUpperCase();

    final hPadding = compact ? 6.0 : 10.0;
    final vPadding = compact ? 3.0 : 5.0;
    final iconSize = compact ? 12.0 : 14.0;

    return Semantics(
      label: 'Severity: $label',
      container: true,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: hPadding, vertical: vPadding),
        decoration: BoxDecoration(
          color: color.withOpacity(0.12),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: color.withOpacity(0.4),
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
            SizedBox(width: compact ? 4 : 5),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: compact ? 11 : 12,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.3,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
