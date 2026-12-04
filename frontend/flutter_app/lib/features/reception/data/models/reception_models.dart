import 'package:raahai/features/applicant/data/models/application_enums.dart';
import 'package:raahai/features/applicant/data/models/application_models.dart';
import 'package:raahai/features/reception/data/models/ai_assessment_model.dart';
import 'package:raahai/features/reception/data/models/volunteer_models.dart';

/// Full dispatch record embedded as `active_dispatch` in case detail.
class DispatchDetail {
  const DispatchDetail({
    required this.id,
    required this.applicationId,
    required this.volunteerId,
    required this.assignedById,
    required this.status,
    this.volunteerInstruction,
    this.smsSentText,
    this.assignedAt,
    this.startedAt,
    this.deliverySubmittedAt,
    this.deliveryNote,
    this.proofUrl,
    this.verificationNote,
    this.completedAt,
    this.volunteer,
  });

  final String id;
  final String applicationId;
  final String volunteerId;
  final String assignedById;
  final String status;
  final String? volunteerInstruction;
  final String? smsSentText;
  final DateTime? assignedAt;
  final DateTime? startedAt;
  final DateTime? deliverySubmittedAt;
  final String? deliveryNote;
  final String? proofUrl;
  final String? verificationNote;
  final DateTime? completedAt;
  final Volunteer? volunteer;

  factory DispatchDetail.fromJson(Map<String, dynamic> json) {
    final volMap = json['volunteer'];
    return DispatchDetail(
      id: (json['id'] ?? '').toString(),
      applicationId: (json['application_id'] ?? '').toString(),
      volunteerId: (json['volunteer_id'] ?? '').toString(),
      assignedById: (json['assigned_by_id'] ?? '').toString(),
      status: (json['status'] ?? '').toString(),
      volunteerInstruction: json['volunteer_instruction']?.toString(),
      smsSentText: json['sms_sent_text']?.toString(),
      assignedAt: _parseDate(json['assigned_at']),
      startedAt: _parseDate(json['started_at']),
      deliverySubmittedAt: _parseDate(json['delivery_submitted_at']),
      deliveryNote: json['delivery_note']?.toString(),
      proofUrl: json['proof_url']?.toString(),
      verificationNote: json['verification_note']?.toString(),
      completedAt: _parseDate(json['completed_at']),
      volunteer: volMap is Map
          ? Volunteer.fromJson(volMap.cast<String, dynamic>())
          : null,
    );
  }
}

/// Complete reception/admin case detail returned by `/reception/applications/{id}`
/// and action endpoints (`/approve`, `/assign-volunteer`, `/raise-objection`, etc.).
class ReceptionCaseDetail {
  const ReceptionCaseDetail({
    required this.summary,
    this.applicantUserId,
    required this.submittedByUserId,
    required this.rawInput,
    this.locationRaw,
    this.hasChildren = false,
    this.medicalEmergency = false,
    this.languageDetected,
    this.descriptionOriginal = '',
    this.descriptionEn = '',
    this.objectionRaisedAt,
    this.lastResubmittedAt,
    this.reviewedById,
    this.reviewedAt,
    this.adminNotes,
    this.rejectionReason,
    this.aiAssessment,
    this.activeDispatch,
    this.statusLogs = const [],
    this.agentTraces = const [],
  });

  final Application summary;
  final String? applicantUserId;
  final String submittedByUserId;
  final String rawInput;
  final String? locationRaw;
  final bool hasChildren;
  final bool medicalEmergency;
  final String? languageDetected;
  final String descriptionOriginal;
  final String descriptionEn;
  final DateTime? objectionRaisedAt;
  final DateTime? lastResubmittedAt;
  final String? reviewedById;
  final DateTime? reviewedAt;
  final String? adminNotes;
  final String? rejectionReason;
  final AiAssessment? aiAssessment;
  final DispatchDetail? activeDispatch;
  final List<ApplicationStatusLog> statusLogs;
  final List<AgentTrace> agentTraces;

  String get id => summary.id;
  String get ticketId => summary.ticketId;
  WorkflowStatus get workflowStatus => summary.workflowStatus;

  factory ReceptionCaseDetail.fromJson(Map<String, dynamic> json) {
    final aiMap = json['ai_assessment'];
    final dispatchMap = json['active_dispatch'];
    final rawLogs = json['status_logs'];
    final rawTraces = json['agent_traces'];
    return ReceptionCaseDetail(
      summary: Application.fromJson(json),
      applicantUserId: json['applicant_user_id']?.toString(),
      submittedByUserId: (json['submitted_by_user_id'] ?? '').toString(),
      rawInput: (json['raw_input'] ?? '').toString(),
      locationRaw: json['location_raw']?.toString(),
      hasChildren: json['has_children'] as bool? ?? false,
      medicalEmergency: json['medical_emergency'] as bool? ?? false,
      languageDetected: json['language_detected']?.toString(),
      descriptionOriginal: (json['description_original'] ?? '').toString(),
      descriptionEn: (json['description_en'] ?? '').toString(),
      objectionRaisedAt: _parseDate(json['objection_raised_at']),
      lastResubmittedAt: _parseDate(json['last_resubmitted_at']),
      reviewedById: json['reviewed_by_id']?.toString(),
      reviewedAt: _parseDate(json['reviewed_at']),
      adminNotes: json['admin_notes']?.toString(),
      rejectionReason: json['rejection_reason']?.toString(),
      aiAssessment: aiMap is Map
          ? AiAssessment.fromJson(aiMap.cast<String, dynamic>())
          : null,
      activeDispatch: dispatchMap is Map
          ? DispatchDetail.fromJson(dispatchMap.cast<String, dynamic>())
          : null,
      statusLogs: rawLogs is List
          ? rawLogs
              .whereType<Map<dynamic, dynamic>>()
              .map(
                (e) =>
                    ApplicationStatusLog.fromJson(e.cast<String, dynamic>()),
              )
              .toList(growable: false)
          : const [],
      agentTraces: rawTraces is List
          ? rawTraces
              .whereType<Map<dynamic, dynamic>>()
              .map((e) => AgentTrace.fromJson(e.cast<String, dynamic>()))
              .toList(growable: false)
          : const [],
    );
  }
}

/// Filter & pagination parameters for `GET /reception/applications`.
class ReceptionQueueFilter {
  const ReceptionQueueFilter({
    this.submissionSource,
    this.workflowStatus,
    this.severityLevel,
    this.crisisType,
    this.location,
    this.search,
    this.sortBy = 'latest',
    this.page = 1,
    this.limit = 20,
  });

  final String? submissionSource;
  final String? workflowStatus;
  final String? severityLevel;
  final String? crisisType;
  final String? location;
  final String? search;
  final String sortBy;
  final int page;
  final int limit;

  Map<String, dynamic> toQueryParameters() => {
        if (submissionSource != null && submissionSource!.isNotEmpty)
          'submission_source': submissionSource,
        if (workflowStatus != null && workflowStatus!.isNotEmpty)
          'workflow_status': workflowStatus,
        if (severityLevel != null && severityLevel!.isNotEmpty)
          'severity_level': severityLevel,
        if (crisisType != null && crisisType!.isNotEmpty)
          'crisis_type': crisisType,
        if (location != null && location!.trim().isNotEmpty)
          'location': location!.trim(),
        if (search != null && search!.trim().isNotEmpty)
          'search': search!.trim(),
        'sort_by': sortBy,
        'page': page,
        'limit': limit,
      };
}

/// Request payload for `POST /reception/applications/{id}/approve`.
class ApproveApplicationInput {
  const ApproveApplicationInput({
    this.adminNotes,
    this.volunteerId,
    this.volunteerInstruction,
    this.smsText,
  });

  final String? adminNotes;
  final String? volunteerId;
  final String? volunteerInstruction;
  final String? smsText;

  Map<String, dynamic> toJson() => {
        if (adminNotes != null && adminNotes!.trim().isNotEmpty)
          'admin_notes': adminNotes!.trim(),
        if (volunteerId != null && volunteerId!.isNotEmpty)
          'volunteer_id': volunteerId,
        if (volunteerInstruction != null &&
            volunteerInstruction!.trim().isNotEmpty)
          'volunteer_instruction': volunteerInstruction!.trim(),
        if (smsText != null && smsText!.trim().isNotEmpty)
          'sms_text': smsText!.trim(),
      };
}

/// Request payload for `POST /reception/applications/{id}/assign-volunteer`.
class AssignVolunteerInput {
  const AssignVolunteerInput({
    required this.volunteerId,
    this.volunteerInstruction,
    this.smsText,
  });

  final String volunteerId;
  final String? volunteerInstruction;
  final String? smsText;

  Map<String, dynamic> toJson() => {
        'volunteer_id': volunteerId,
        if (volunteerInstruction != null &&
            volunteerInstruction!.trim().isNotEmpty)
          'volunteer_instruction': volunteerInstruction!.trim(),
        if (smsText != null && smsText!.trim().isNotEmpty)
          'sms_text': smsText!.trim(),
      };
}

/// Request payload for `POST /reception/applications/{id}/raise-objection`.
class RaiseObjectionInput {
  const RaiseObjectionInput({
    required this.reasons,
    this.adminNotes,
  });

  final List<String> reasons;
  final String? adminNotes;

  Map<String, dynamic> toJson() => {
        'reasons':
            reasons.map((r) => r.trim()).where((r) => r.isNotEmpty).toList(),
        if (adminNotes != null && adminNotes!.trim().isNotEmpty)
          'admin_notes': adminNotes!.trim(),
      };
}

/// Request payload for `POST /reception/applications/{id}/reject`.
class RejectApplicationInput {
  const RejectApplicationInput({
    required this.reason,
    this.adminNotes,
  });

  final String reason;
  final String? adminNotes;

  Map<String, dynamic> toJson() => {
        'reason': reason.trim(),
        if (adminNotes != null && adminNotes!.trim().isNotEmpty)
          'admin_notes': adminNotes!.trim(),
      };
}

/// Request payload for `POST /reception/applications/{id}/complete`.
class CompleteApplicationInput {
  const CompleteApplicationInput({this.completionNote});

  final String? completionNote;

  Map<String, dynamic> toJson() => {
        if (completionNote != null && completionNote!.trim().isNotEmpty)
          'completion_note': completionNote!.trim(),
      };
}

/// Request payload for `POST /reception/applications/{id}/reopen-task`.
class ReopenTaskInput {
  const ReopenTaskInput({required this.reason});

  final String reason;

  Map<String, dynamic> toJson() => {'reason': reason.trim()};
}

/// Created row summary inside [BulkUploadResult].
class BulkUploadTicketItem {
  const BulkUploadTicketItem({
    required this.row,
    required this.applicationId,
    required this.ticketId,
    this.applicantName,
  });

  final int row;
  final String applicationId;
  final String ticketId;
  final String? applicantName;

  factory BulkUploadTicketItem.fromJson(Map<String, dynamic> json) {
    return BulkUploadTicketItem(
      row: (json['row'] as num?)?.toInt() ?? 0,
      applicationId: (json['application_id'] ?? '').toString(),
      ticketId: (json['ticket_id'] ?? '').toString(),
      applicantName: json['applicant_name']?.toString(),
    );
  }
}

/// Failed row entry inside [BulkUploadResult].
class BulkUploadErrorItem {
  const BulkUploadErrorItem({
    required this.row,
    required this.reason,
  });

  final int row;
  final String reason;

  factory BulkUploadErrorItem.fromJson(Map<String, dynamic> json) {
    return BulkUploadErrorItem(
      row: (json['row'] as num?)?.toInt() ?? 0,
      reason: (json['reason'] ?? '').toString(),
    );
  }
}

/// Result payload from `POST /reception/bulk-upload`.
class BulkUploadResult {
  const BulkUploadResult({
    required this.totalRows,
    required this.importedCount,
    required this.failedCount,
    this.createdTickets = const [],
    this.errors = const [],
  });

  final int totalRows;
  final int importedCount;
  final int failedCount;
  final List<BulkUploadTicketItem> createdTickets;
  final List<BulkUploadErrorItem> errors;

  factory BulkUploadResult.fromJson(Map<String, dynamic> json) {
    final rawTickets = json['created_tickets'];
    final rawErrors = json['errors'];
    return BulkUploadResult(
      totalRows: (json['total_rows'] as num?)?.toInt() ?? 0,
      importedCount: (json['imported_count'] as num?)?.toInt() ?? 0,
      failedCount: (json['failed_count'] as num?)?.toInt() ?? 0,
      createdTickets: rawTickets is List
          ? rawTickets
              .whereType<Map<dynamic, dynamic>>()
              .map(
                (e) => BulkUploadTicketItem.fromJson(e.cast<String, dynamic>()),
              )
              .toList(growable: false)
          : const [],
      errors: rawErrors is List
          ? rawErrors
              .whereType<Map<dynamic, dynamic>>()
              .map(
                (e) => BulkUploadErrorItem.fromJson(e.cast<String, dynamic>()),
              )
              .toList(growable: false)
          : const [],
    );
  }
}

DateTime? _parseDate(dynamic value) {
  if (value == null) return null;
  return DateTime.tryParse(value.toString());
}
