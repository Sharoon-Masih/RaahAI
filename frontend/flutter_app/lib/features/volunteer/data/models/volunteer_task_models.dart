import 'package:flutter/foundation.dart';

import '../../../../core/network/pagination_meta.dart';

/// Execution status of a volunteer dispatch record.
enum VolunteerTaskStatus {
  assigned,
  inProgress,
  deliverySubmitted,
  completed,
  reassigned,
  cancelled;

  static VolunteerTaskStatus fromApi(String? raw) {
    switch (raw?.toUpperCase().trim()) {
      case 'IN_PROGRESS':
        return VolunteerTaskStatus.inProgress;
      case 'DELIVERY_SUBMITTED':
        return VolunteerTaskStatus.deliverySubmitted;
      case 'COMPLETED':
        return VolunteerTaskStatus.completed;
      case 'REASSIGNED':
        return VolunteerTaskStatus.reassigned;
      case 'CANCELLED':
        return VolunteerTaskStatus.cancelled;
      case 'ASSIGNED':
      default:
        return VolunteerTaskStatus.assigned;
    }
  }

  String toApi() {
    switch (this) {
      case VolunteerTaskStatus.assigned:
        return 'ASSIGNED';
      case VolunteerTaskStatus.inProgress:
        return 'IN_PROGRESS';
      case VolunteerTaskStatus.deliverySubmitted:
        return 'DELIVERY_SUBMITTED';
      case VolunteerTaskStatus.completed:
        return 'COMPLETED';
      case VolunteerTaskStatus.reassigned:
        return 'REASSIGNED';
      case VolunteerTaskStatus.cancelled:
        return 'CANCELLED';
    }
  }

  String get displayName {
    switch (this) {
      case VolunteerTaskStatus.assigned:
        return 'Assigned';
      case VolunteerTaskStatus.inProgress:
        return 'In Progress';
      case VolunteerTaskStatus.deliverySubmitted:
        return 'Submitted';
      case VolunteerTaskStatus.completed:
        return 'Completed';
      case VolunteerTaskStatus.reassigned:
        return 'Reassigned';
      case VolunteerTaskStatus.cancelled:
        return 'Cancelled';
    }
  }
}

/// Task record representation matching backend `VolunteerTaskResponse`.
@immutable
class VolunteerTask {
  const VolunteerTask({
    required this.dispatchId,
    required this.applicationId,
    required this.ticketId,
    required this.dispatchStatus,
    required this.workflowStatus,
    this.applicantName,
    this.applicantPhone,
    this.location,
    this.crisisType,
    this.familySize = 1,
    this.severityLevel,
    this.severityScore,
    this.timeSensitivity,
    this.recommendedActionPlan,
    this.recommendedResource,
    this.volunteerInstruction,
    required this.assignedAt,
    this.startedAt,
    this.deliverySubmittedAt,
    this.deliveryNote,
    this.proofUrl,
    this.verificationNote,
    this.completedAt,
  });

  final String dispatchId;
  final String applicationId;
  final String ticketId;
  final VolunteerTaskStatus dispatchStatus;
  final String workflowStatus;
  final String? applicantName;
  final String? applicantPhone;
  final String? location;
  final String? crisisType;
  final int familySize;
  final String? severityLevel;
  final double? severityScore;
  final String? timeSensitivity;
  final String? recommendedActionPlan;
  final String? recommendedResource;
  final String? volunteerInstruction;
  final DateTime assignedAt;
  final DateTime? startedAt;
  final DateTime? deliverySubmittedAt;
  final String? deliveryNote;
  final String? proofUrl;
  final String? verificationNote;
  final DateTime? completedAt;

  /// Reason provided by reception if the delivery was reopened or needs revision.
  String? get reopenReason => verificationNote;

  /// True if task has not been started yet and can be moved to IN_PROGRESS.
  bool get canStart => dispatchStatus == VolunteerTaskStatus.assigned;

  /// True if volunteer can submit delivery proof/notes.
  bool get canSubmitCompletion =>
      dispatchStatus == VolunteerTaskStatus.assigned ||
      dispatchStatus == VolunteerTaskStatus.inProgress;

  /// True if delivery has been approved and marked as completed.
  bool get isCompleted => dispatchStatus == VolunteerTaskStatus.completed;

  /// True if delivery proof was submitted and is pending reception verification.
  bool get isSubmitted =>
      dispatchStatus == VolunteerTaskStatus.deliverySubmitted;

  /// True if volunteer is actively working on this mission.
  bool get isInProgress => dispatchStatus == VolunteerTaskStatus.inProgress;

  factory VolunteerTask.fromJson(Map<String, dynamic> json) {
    return VolunteerTask(
      dispatchId: (json['dispatch_id'] ?? '').toString(),
      applicationId: (json['application_id'] ?? '').toString(),
      ticketId: (json['ticket_id'] ?? '').toString(),
      dispatchStatus:
          VolunteerTaskStatus.fromApi(json['dispatch_status']?.toString()),
      workflowStatus: (json['workflow_status'] ?? '').toString(),
      applicantName: json['applicant_name']?.toString(),
      applicantPhone: json['applicant_phone']?.toString(),
      location: json['location']?.toString(),
      crisisType: json['crisis_type']?.toString(),
      familySize: (json['family_size'] as num?)?.toInt() ?? 1,
      severityLevel: json['severity_level']?.toString(),
      severityScore: (json['severity_score'] as num?)?.toDouble(),
      timeSensitivity: json['time_sensitivity']?.toString(),
      recommendedActionPlan: json['recommended_action_plan']?.toString(),
      recommendedResource: json['recommended_resource']?.toString(),
      volunteerInstruction: json['volunteer_instruction']?.toString(),
      assignedAt: json['assigned_at'] != null
          ? DateTime.tryParse(json['assigned_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
      startedAt: json['started_at'] != null
          ? DateTime.tryParse(json['started_at'].toString())
          : null,
      deliverySubmittedAt: json['delivery_submitted_at'] != null
          ? DateTime.tryParse(json['delivery_submitted_at'].toString())
          : null,
      deliveryNote: json['delivery_note']?.toString(),
      proofUrl: json['proof_url']?.toString(),
      verificationNote: json['verification_note']?.toString(),
      completedAt: json['completed_at'] != null
          ? DateTime.tryParse(json['completed_at'].toString())
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'dispatch_id': dispatchId,
      'application_id': applicationId,
      'ticket_id': ticketId,
      'dispatch_status': dispatchStatus.toApi(),
      'workflow_status': workflowStatus,
      'applicant_name': applicantName,
      'applicant_phone': applicantPhone,
      'location': location,
      'crisis_type': crisisType,
      'family_size': familySize,
      'severity_level': severityLevel,
      'severity_score': severityScore,
      'time_sensitivity': timeSensitivity,
      'recommended_action_plan': recommendedActionPlan,
      'recommended_resource': recommendedResource,
      'volunteer_instruction': volunteerInstruction,
      'assigned_at': assignedAt.toIso8601String(),
      'started_at': startedAt?.toIso8601String(),
      'delivery_submitted_at': deliverySubmittedAt?.toIso8601String(),
      'delivery_note': deliveryNote,
      'proof_url': proofUrl,
      'verification_note': verificationNote,
      'completed_at': completedAt?.toIso8601String(),
    };
  }

  VolunteerTask copyWith({
    String? dispatchId,
    String? applicationId,
    String? ticketId,
    VolunteerTaskStatus? dispatchStatus,
    String? workflowStatus,
    String? applicantName,
    String? applicantPhone,
    String? location,
    String? crisisType,
    int? familySize,
    String? severityLevel,
    double? severityScore,
    String? timeSensitivity,
    String? recommendedActionPlan,
    String? recommendedResource,
    String? volunteerInstruction,
    DateTime? assignedAt,
    DateTime? startedAt,
    DateTime? deliverySubmittedAt,
    String? deliveryNote,
    String? proofUrl,
    String? verificationNote,
    DateTime? completedAt,
  }) {
    return VolunteerTask(
      dispatchId: dispatchId ?? this.dispatchId,
      applicationId: applicationId ?? this.applicationId,
      ticketId: ticketId ?? this.ticketId,
      dispatchStatus: dispatchStatus ?? this.dispatchStatus,
      workflowStatus: workflowStatus ?? this.workflowStatus,
      applicantName: applicantName ?? this.applicantName,
      applicantPhone: applicantPhone ?? this.applicantPhone,
      location: location ?? this.location,
      crisisType: crisisType ?? this.crisisType,
      familySize: familySize ?? this.familySize,
      severityLevel: severityLevel ?? this.severityLevel,
      severityScore: severityScore ?? this.severityScore,
      timeSensitivity: timeSensitivity ?? this.timeSensitivity,
      recommendedActionPlan:
          recommendedActionPlan ?? this.recommendedActionPlan,
      recommendedResource: recommendedResource ?? this.recommendedResource,
      volunteerInstruction: volunteerInstruction ?? this.volunteerInstruction,
      assignedAt: assignedAt ?? this.assignedAt,
      startedAt: startedAt ?? this.startedAt,
      deliverySubmittedAt: deliverySubmittedAt ?? this.deliverySubmittedAt,
      deliveryNote: deliveryNote ?? this.deliveryNote,
      proofUrl: proofUrl ?? this.proofUrl,
      verificationNote: verificationNote ?? this.verificationNote,
      completedAt: completedAt ?? this.completedAt,
    );
  }
}

/// Filter criteria for querying `/volunteer/tasks`.
@immutable
class VolunteerTaskListFilter {
  const VolunteerTaskListFilter({
    this.status,
    this.page = 1,
    this.limit = 20,
  });

  final VolunteerTaskStatus? status;
  final int page;
  final int limit;

  Map<String, dynamic> toQueryParameters() {
    final params = <String, dynamic>{
      'page': page,
      'limit': limit,
    };
    if (status != null) {
      params['status'] = status!.toApi();
    }
    return params;
  }

  VolunteerTaskListFilter copyWith({
    VolunteerTaskStatus? status,
    bool clearStatus = false,
    int? page,
    int? limit,
  }) {
    return VolunteerTaskListFilter(
      status: clearStatus ? null : (status ?? this.status),
      page: page ?? this.page,
      limit: limit ?? this.limit,
    );
  }
}

/// Paginated tasks list returned by `GET /volunteer/tasks`.
@immutable
class VolunteerTaskListPage {
  const VolunteerTaskListPage({
    required this.pagination,
    required this.data,
  });

  final PaginationMeta pagination;
  final List<VolunteerTask> data;

  factory VolunteerTaskListPage.fromJson(Map<String, dynamic> json) {
    final paginationJson = json['pagination'] as Map<String, dynamic>? ?? {};
    final rawList = json['data'] as List<dynamic>? ?? const [];
    return VolunteerTaskListPage(
      pagination: PaginationMeta.fromJson(paginationJson),
      data: rawList
          .whereType<Map<String, dynamic>>()
          .map(VolunteerTask.fromJson)
          .toList(),
    );
  }
}

/// Payload for submitting delivery completion via `POST /volunteer/tasks/{dispatch_id}/submit-completion`.
@immutable
class SubmitCompletionInput {
  const SubmitCompletionInput({
    required this.deliveryNote,
    this.proofUrl,
  });

  final String deliveryNote;
  final String? proofUrl;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'delivery_note': deliveryNote.trim(),
      if (proofUrl != null && proofUrl!.trim().isNotEmpty)
        'proof_url': proofUrl!.trim(),
    };
  }
}
