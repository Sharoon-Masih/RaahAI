/// Critical case summary item inside `DashboardSummary.recentCriticalCases`.
class CriticalCaseItem {
  const CriticalCaseItem({
    required this.applicationId,
    required this.ticketId,
    this.applicantName,
    this.crisisType,
    this.severityScore,
    this.severityLevel,
    required this.workflowStatus,
    required this.submissionSource,
    this.location,
  });

  final String applicationId;
  final String ticketId;
  final String? applicantName;
  final String? crisisType;
  final double? severityScore;
  final String? severityLevel;
  final String workflowStatus;
  final String submissionSource;
  final String? location;

  factory CriticalCaseItem.fromJson(Map<String, dynamic> json) {
    return CriticalCaseItem(
      applicationId: (json['application_id'] ?? '').toString(),
      ticketId: (json['ticket_id'] ?? '').toString(),
      applicantName: json['applicant_name']?.toString(),
      crisisType: json['crisis_type']?.toString(),
      severityScore: (json['severity_score'] as num?)?.toDouble(),
      severityLevel: json['severity_level']?.toString(),
      workflowStatus: (json['workflow_status'] ?? '').toString(),
      submissionSource: (json['submission_source'] ?? '').toString(),
      location: json['location']?.toString(),
    );
  }
}

/// Volunteer capacity snapshot from `DashboardSummary.volunteerMetrics`.
class VolunteerMetrics {
  const VolunteerMetrics({
    this.total = 0,
    this.available = 0,
    this.busy = 0,
  });

  final int total;
  final int available;
  final int busy;

  factory VolunteerMetrics.fromJson(Map<String, dynamic> json) {
    return VolunteerMetrics(
      total: (json['total'] as num?)?.toInt() ?? 0,
      available: (json['available'] as num?)?.toInt() ?? 0,
      busy: (json['busy'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Severity counts from `DashboardSummary.severityBreakdown`.
class SeverityBreakdown {
  const SeverityBreakdown({
    this.critical = 0,
    this.high = 0,
    this.medium = 0,
    this.low = 0,
    this.raw = const {},
  });

  final int critical;
  final int high;
  final int medium;
  final int low;
  final Map<String, int> raw;

  factory SeverityBreakdown.fromJson(Map<String, dynamic> json) {
    final mapped = _intMap(json);
    return SeverityBreakdown(
      critical: mapped['CRITICAL'] ?? 0,
      high: mapped['HIGH'] ?? 0,
      medium: mapped['MEDIUM'] ?? 0,
      low: mapped['LOW'] ?? 0,
      raw: mapped,
    );
  }
}

/// Aggregated reception/admin statistics from `GET /dashboard/summary`.
class DashboardSummary {
  const DashboardSummary({
    this.totalApplications = 0,
    this.byStatus = const {},
    this.bySource = const {},
    this.severityBreakdown = const SeverityBreakdown(),
    this.crisisBreakdown = const {},
    this.volunteerMetrics = const VolunteerMetrics(),
    this.recentCriticalCases = const [],
  });

  final int totalApplications;
  final Map<String, int> byStatus;
  final Map<String, int> bySource;
  final SeverityBreakdown severityBreakdown;
  final Map<String, int> crisisBreakdown;
  final VolunteerMetrics volunteerMetrics;
  final List<CriticalCaseItem> recentCriticalCases;

  factory DashboardSummary.fromJson(Map<String, dynamic> json) {
    final rawRecent = json['recent_critical_cases'];
    return DashboardSummary(
      totalApplications: (json['total_applications'] as num?)?.toInt() ?? 0,
      byStatus: _intMap(json['by_status']),
      bySource: _intMap(json['by_source']),
      severityBreakdown: SeverityBreakdown.fromJson(
        (json['severity_breakdown'] as Map?)?.cast<String, dynamic>() ??
            const {},
      ),
      crisisBreakdown: _intMap(json['crisis_breakdown']),
      volunteerMetrics: VolunteerMetrics.fromJson(
        (json['volunteer_metrics'] as Map?)?.cast<String, dynamic>() ??
            const {},
      ),
      recentCriticalCases: rawRecent is List
          ? rawRecent
              .whereType<Map<dynamic, dynamic>>()
              .map((e) => CriticalCaseItem.fromJson(e.cast<String, dynamic>()))
              .toList(growable: false)
          : const [],
    );
  }
}

Map<String, int> _intMap(dynamic raw) {
  if (raw is! Map<dynamic, dynamic>) return const {};
  return raw.map<String, int>(
    (k, v) => MapEntry(k.toString(), (v as num?)?.toInt() ?? 0),
  );
}
