import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../theme/app_theme_extension.dart';
import 'status_chip.dart';
import 'severity_badge.dart';

/// Standard card for displaying a case row/item across applicant and reception views.
/// Ticket ID, crisis icon, status chip, date, and one-line summary.
class CaseCard extends StatelessWidget {
  const CaseCard({
    super.key,
    required this.ticketId,
    required this.crisisType,
    required this.status,
    required this.date,
    required this.summary,
    this.severity,
    this.applicantName,
    this.onTap,
  });

  final String ticketId;
  final String crisisType;
  final String status;
  final DateTime date;
  final String summary;
  final String? severity;
  final String? applicantName;
  final VoidCallback? onTap;

  IconData _getCrisisIcon(String crisis) {
    switch (crisis.toLowerCase()) {
      case 'food':
        return Icons.restaurant_rounded;
      case 'medical':
        return Icons.medical_services_rounded;
      case 'education':
        return Icons.school_rounded;
      case 'emergency_cash':
        return Icons.payments_rounded;
      case 'flood_relief':
        return Icons.flood_rounded;
      default:
        return Icons.help_outline_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;
    final dateFormatted = DateFormat('dd MMM yyyy, HH:mm').format(date);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Ink(
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: appTheme.borderColor, width: 1),
            boxShadow: appTheme.cardShadow,
          ),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header: Crisis icon + Ticket ID + Status chip
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      _getCrisisIcon(crisisType),
                      size: 20,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Hero(
                          tag: 'case-ticket-$ticketId',
                          child: Material(
                            type: MaterialType.transparency,
                            child: Text(
                              ticketId,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                fontFeatures: const [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                        ),
                        if (applicantName != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            applicantName!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.textTheme.bodySmall?.color?.withOpacity(0.8),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  StatusChip(status: status, compact: true),
                ],
              ),
              const SizedBox(height: 12),
              // Summary
              Text(
                summary,
                style: theme.textTheme.bodyMedium,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 12),
              // Footer: Date & optional Severity
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    dateFormatted,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.textTheme.bodySmall?.color?.withOpacity(0.6),
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  if (severity != null)
                    SeverityBadge(severity: severity!, compact: true),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
