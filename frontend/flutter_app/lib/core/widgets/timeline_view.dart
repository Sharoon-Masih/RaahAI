import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../theme/app_theme_extension.dart';

/// Data class representing an entry in a case status timeline.
class TimelineEntry {
  const TimelineEntry({
    required this.status,
    required this.timestamp,
    this.title,
    this.description,
    this.actor,
    this.isDone = true,
  });

  final String status;
  final DateTime timestamp;
  final String? title;
  final String? description;
  final String? actor;
  final bool isDone;
}

/// Vertical timeline view displaying status logs with status icons, connecting lines,
/// timestamps, and optional notes/actors.
class TimelineView extends StatelessWidget {
  const TimelineView({
    super.key,
    required this.entries,
    this.shrinkWrap = true,
    this.physics,
  });

  final List<TimelineEntry> entries;
  final bool shrinkWrap;
  final ScrollPhysics? physics;

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    final appTheme = context.appTheme;

    return ListView.builder(
      shrinkWrap: shrinkWrap,
      physics: physics ?? const NeverScrollableScrollPhysics(),
      itemCount: entries.length,
      itemBuilder: (context, index) {
        final entry = entries[index];
        final isLast = index == entries.length - 1;
        final color = appTheme.getStatusColor(entry.status);
        final icon = appTheme.getStatusIcon(entry.status);
        final statusLabel = entry.title ?? appTheme.getStatusLabel(entry.status);
        final timeStr = DateFormat('dd MMM, HH:mm').format(entry.timestamp);

        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Icon node and connector column
              Column(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: color.withOpacity(entry.isDone ? 0.15 : 0.05),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: entry.isDone ? color : appTheme.borderColor,
                        width: 2,
                      ),
                    ),
                    child: Center(
                      child: Icon(
                        icon,
                        size: 16,
                        color: entry.isDone ? color : theme.disabledColor,
                      ),
                    ),
                  ),
                  if (!isLast)
                    Expanded(
                      child: Container(
                        width: 2,
                        margin: const EdgeInsets.symmetric(vertical: 4),
                        color: appTheme.borderColor,
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 14),
              // Content details column
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(bottom: isLast ? 0 : 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              statusLabel,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: entry.isDone ? theme.textTheme.bodyLarge?.color : theme.disabledColor,
                              ),
                            ),
                          ),
                          Text(
                            timeStr,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.textTheme.bodySmall?.color?.withOpacity(0.6),
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                      if (entry.actor != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          entry.actor!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: color,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                      if (entry.description != null && entry.description!.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          entry.description!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.textTheme.bodyMedium?.color?.withOpacity(0.85),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
