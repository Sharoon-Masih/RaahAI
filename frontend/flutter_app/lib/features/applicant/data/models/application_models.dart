import 'package:flutter/foundation.dart';

import '../../../../core/network/pagination_meta.dart';
import 'application_enums.dart';

/// List item model matching `ApplicationSummaryResponse`.
@immutable
class Application {
  const Application({
    required this.id,
    required this.ticketId,
    required this.submissionSource,
    required this.workflowStatus,
    this.applicantName,
    this.phone,
    this.locationNormalized,
    this.crisisType,
    required this.familySize,
    required this.incomeMonthly,
    this.objectionSource,
    this.objectionReasons = const [],
    this.resubmissionCount = 0,
    this.severityScore,
    this.severityLevel,
    this.timeSensitivity,
    this.assignedVolunteerName,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String ticketId;
  final SubmissionSource submissionSource;
  final WorkflowStatus workflowStatus;
  final String? applicantName;
  final String? phone;
  final String? locationNormalized;
  final CrisisType? crisisType;
  final int familySize;
  final int incomeMonthly;
  final ObjectionSource? objectionSource;
  final List<String> objectionReasons;
  final int resubmissionCount;
  final double? severityScore;
  final String? severityLevel;
  final String? timeSensitivity;
  final String? assignedVolunteerName;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory Application.fromJson(Map<String, dynamic> json) {
    final rawReasons = json['objection_reasons'];
    return Application(
      id: (json['id'] ?? '').toString(),
      ticketId: (json['ticket_id'] ?? '').toString(),
      submissionSource:
          SubmissionSource.fromApi(json['submission_source']?.toString()),
      workflowStatus:
          WorkflowStatus.fromApi(json['workflow_status']?.toString()),
      applicantName: json['applicant_name']?.toString(),
      phone: json['phone']?.toString(),
      locationNormalized: json['location_normalized']?.toString(),
      crisisType: CrisisType.fromApi(json['crisis_type']?.toString()),
      familySize: (json['family_size'] as num?)?.toInt() ?? 1,
      incomeMonthly: (json['income_monthly'] as num?)?.toInt() ?? 0,
      objectionSource:
          ObjectionSource.fromApi(json['objection_source']?.toString()),
      objectionReasons: rawReasons is List
          ? rawReasons.map((e) => e.toString()).toList()
          : const [],
      resubmissionCount: (json['resubmission_count'] as num?)?.toInt() ?? 0,
      severityScore: (json['severity_score'] as num?)?.toDouble(),
      severityLevel: json['severity_level']?.toString(),
      timeSensitivity: json['time_sensitivity']?.toString(),
      assignedVolunteerName: json['assigned_volunteer_name']?.toString(),
      createdAt: DateTime.tryParse((json['created_at'] ?? '').toString()) ??
          DateTime.now(),
      updatedAt: DateTime.tryParse((json['updated_at'] ?? '').toString()) ??
          DateTime.now(),
    );
  }
}

/// Timeline entry parsed from `status_logs` in application detail.
@immutable
class ApplicationStatusLog {
  const ApplicationStatusLog({
    required this.id,
    this.fromStatus,
    required this.toStatus,
    this.changedById,
    this.note,
    required this.createdAt,
  });

  final String id;
  final String? fromStatus;
  final String toStatus;
  final String? changedById;
  final String? note;
  final DateTime createdAt;

  factory ApplicationStatusLog.fromJson(Map<String, dynamic> json) {
    return ApplicationStatusLog(
      id: (json['id'] ?? '').toString(),
      fromStatus: json['from_status']?.toString(),
      toStatus: (json['to_status'] ?? '').toString(),
      changedById: json['changed_by_id']?.toString(),
      note: json['note']?.toString(),
      createdAt: DateTime.tryParse((json['created_at'] ?? '').toString()) ??
          DateTime.now(),
    );
  }
}

/// Active dispatch summary attached to `ApplicationDetail`.
@immutable
class DispatchSummary {
  const DispatchSummary({
    required this.id,
    required this.status,
    this.volunteerInstruction,
    this.assignedAt,
    this.startedAt,
    this.deliverySubmittedAt,
    this.deliveryNote,
    this.proofUrl,
    this.verificationNote,
    this.completedAt,
    this.volunteerName,
    this.volunteerPhone,
  });

  final String id;
  final String status;
  final String? volunteerInstruction;
  final DateTime? assignedAt;
  final DateTime? startedAt;
  final DateTime? deliverySubmittedAt;
  final String? deliveryNote;
  final String? proofUrl;
  final String? verificationNote;
  final DateTime? completedAt;
  final String? volunteerName;
  final String? volunteerPhone;

  factory DispatchSummary.fromJson(Map<String, dynamic> json) {
    final vol = json['volunteer'];
    String? volName;
    String? volPhone;
    if (vol is Map) {
      volName = vol['full_name']?.toString() ?? vol['name']?.toString();
      volPhone = vol['phone']?.toString();
    }

    return DispatchSummary(
      id: (json['id'] ?? '').toString(),
      status: (json['status'] ?? '').toString(),
      volunteerInstruction: json['volunteer_instruction']?.toString(),
      assignedAt: json['assigned_at'] != null
          ? DateTime.tryParse(json['assigned_at'].toString())
          : null,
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
      volunteerName: volName,
      volunteerPhone: volPhone,
    );
  }
}

/// AI assessment summary attached to `ApplicationDetail`.
@immutable
class AiSummary {
  const AiSummary({
    required this.id,
    this.pipelineStatus,
    this.pipelineStage,
    this.validationStatus,
    this.severityScore,
    this.severityLevel,
    this.timeSensitivity,
    this.keyInsight,
    this.recommendedActionPlan,
    this.recommendedResource,
  });

  final String id;
  final String? pipelineStatus;
  final String? pipelineStage;
  final String? validationStatus;
  final double? severityScore;
  final String? severityLevel;
  final String? timeSensitivity;
  final String? keyInsight;
  final String? recommendedActionPlan;
  final String? recommendedResource;

  factory AiSummary.fromJson(Map<String, dynamic> json) {
    return AiSummary(
      id: (json['id'] ?? '').toString(),
      pipelineStatus: json['pipeline_status']?.toString(),
      pipelineStage: json['pipeline_stage']?.toString(),
      validationStatus: json['validation_status']?.toString(),
      severityScore: (json['severity_score'] as num?)?.toDouble(),
      severityLevel: json['severity_level']?.toString(),
      timeSensitivity: json['time_sensitivity']?.toString(),
      keyInsight: json['key_insight']?.toString(),
      recommendedActionPlan: json['recommended_action_plan']?.toString(),
      recommendedResource: json['recommended_resource']?.toString(),
    );
  }
}

/// Full applicant detail model matching `ApplicationDetailResponse`.
@immutable
class ApplicationDetail extends Application {
  const ApplicationDetail({
    required super.id,
    required super.ticketId,
    required super.submissionSource,
    required super.workflowStatus,
    super.applicantName,
    super.phone,
    super.locationNormalized,
    super.crisisType,
    required super.familySize,
    required super.incomeMonthly,
    super.objectionSource,
    super.objectionReasons,
    super.resubmissionCount,
    super.severityScore,
    super.severityLevel,
    super.timeSensitivity,
    super.assignedVolunteerName,
    required super.createdAt,
    required super.updatedAt,
    this.applicantUserId,
    required this.submittedByUserId,
    required this.rawInput,
    this.locationRaw,
    this.hasChildren = false,
    this.medicalEmergency = false,
    this.languageDetected,
    required this.descriptionOriginal,
    required this.descriptionEn,
    this.objectionRaisedAt,
    this.lastResubmittedAt,
    this.reviewedAt,
    this.rejectionReason,
    this.aiSummary,
    this.activeDispatch,
    this.statusLogs = const [],
  });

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
  final DateTime? reviewedAt;
  final String? rejectionReason;
  final AiSummary? aiSummary;
  final DispatchSummary? activeDispatch;
  final List<ApplicationStatusLog> statusLogs;

  factory ApplicationDetail.fromJson(Map<String, dynamic> json) {
    final base = Application.fromJson(json);
    final rawAi = json['ai_assessment'];
    final rawDispatch = json['active_dispatch'];
    final rawLogs = json['status_logs'];

    return ApplicationDetail(
      id: base.id,
      ticketId: base.ticketId,
      submissionSource: base.submissionSource,
      workflowStatus: base.workflowStatus,
      applicantName: base.applicantName,
      phone: base.phone,
      locationNormalized: base.locationNormalized,
      crisisType: base.crisisType,
      familySize: base.familySize,
      incomeMonthly: base.incomeMonthly,
      objectionSource: base.objectionSource,
      objectionReasons: base.objectionReasons,
      resubmissionCount: base.resubmissionCount,
      severityScore: base.severityScore,
      severityLevel: base.severityLevel,
      timeSensitivity: base.timeSensitivity,
      assignedVolunteerName: base.assignedVolunteerName,
      createdAt: base.createdAt,
      updatedAt: base.updatedAt,
      applicantUserId: json['applicant_user_id']?.toString(),
      submittedByUserId: (json['submitted_by_user_id'] ?? '').toString(),
      rawInput: (json['raw_input'] ?? '').toString(),
      locationRaw: json['location_raw']?.toString(),
      hasChildren: json['has_children'] as bool? ?? false,
      medicalEmergency: json['medical_emergency'] as bool? ?? false,
      languageDetected: json['language_detected']?.toString(),
      descriptionOriginal: (json['description_original'] ?? '').toString(),
      descriptionEn: (json['description_en'] ?? '').toString(),
      objectionRaisedAt: json['objection_raised_at'] != null
          ? DateTime.tryParse(json['objection_raised_at'].toString())
          : null,
      lastResubmittedAt: json['last_resubmitted_at'] != null
          ? DateTime.tryParse(json['last_resubmitted_at'].toString())
          : null,
      reviewedAt: json['reviewed_at'] != null
          ? DateTime.tryParse(json['reviewed_at'].toString())
          : null,
      rejectionReason: json['rejection_reason']?.toString(),
      aiSummary: rawAi is Map
          ? AiSummary.fromJson(Map<String, dynamic>.from(rawAi))
          : null,
      activeDispatch: rawDispatch is Map
          ? DispatchSummary.fromJson(Map<String, dynamic>.from(rawDispatch))
          : null,
      statusLogs: rawLogs is List
          ? rawLogs
              .whereType<Map<dynamic, dynamic>>()
              .map(
                (m) =>
                    ApplicationStatusLog.fromJson(Map<String, dynamic>.from(m)),
              )
              .toList()
          : const [],
    );
  }
}

/// Result returned by `POST /applications` and `PATCH /applications/{id}/resubmit`.
@immutable
class SubmitApplicationResult {
  const SubmitApplicationResult({
    required this.success,
    required this.message,
    required this.applicationId,
    required this.ticketId,
    required this.workflowStatus,
    this.isDuplicate = false,
  });

  final bool success;
  final String message;
  final String applicationId;
  final String ticketId;
  final WorkflowStatus workflowStatus;
  final bool isDuplicate;

  factory SubmitApplicationResult.fromJson(Map<String, dynamic> json) {
    return SubmitApplicationResult(
      success: json['success'] as bool? ?? true,
      message: (json['message'] ?? '').toString(),
      applicationId: (json['application_id'] ?? '').toString(),
      ticketId: (json['ticket_id'] ?? '').toString(),
      workflowStatus:
          WorkflowStatus.fromApi(json['workflow_status']?.toString()),
      isDuplicate: json['is_duplicate'] as bool? ?? false,
    );
  }
}

/// Paginated wrapper for `GET /applications/my`.
@immutable
class ApplicationListPage {
  const ApplicationListPage({
    required this.pagination,
    required this.items,
  });

  final PaginationMeta pagination;
  final List<Application> items;

  factory ApplicationListPage.fromJson(Map<String, dynamic> json) {
    final rawPagination = json['pagination'];
    final rawData = json['data'];

    return ApplicationListPage(
      pagination: rawPagination is Map
          ? PaginationMeta.fromJson(Map<String, dynamic>.from(rawPagination))
          : const PaginationMeta(
              page: 1,
              limit: 20,
              totalRecords: 0,
              totalPages: 0,
              hasNext: false,
              hasPrev: false,
            ),
      items: rawData is List
          ? rawData
              .whereType<Map<dynamic, dynamic>>()
              .map((m) => Application.fromJson(Map<String, dynamic>.from(m)))
              .toList()
          : const [],
    );
  }
}

/// Payload for `POST /applications`.
@immutable
class SubmitApplicationInput {
  const SubmitApplicationInput({
    this.rawInput,
    this.applicantName,
    this.phone,
    this.locationText,
    this.crisisType,
    this.familySize,
    this.incomeMonthly,
    this.description,
  });

  final String? rawInput;
  final String? applicantName;
  final String? phone;
  final String? locationText;
  final CrisisType? crisisType;
  final int? familySize;
  final int? incomeMonthly;
  final String? description;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      if (rawInput != null && rawInput!.trim().isNotEmpty)
        'raw_input': rawInput!.trim(),
      if (applicantName != null && applicantName!.trim().isNotEmpty)
        'applicant_name': applicantName!.trim(),
      if (phone != null && phone!.trim().isNotEmpty) 'phone': phone!.trim(),
      if (locationText != null && locationText!.trim().isNotEmpty)
        'location_text': locationText!.trim(),
      if (crisisType != null) 'crisis_type': crisisType!.toApi(),
      if (familySize != null) 'family_size': familySize,
      if (incomeMonthly != null) 'income_monthly': incomeMonthly,
      if (description != null && description!.trim().isNotEmpty)
        'description': description!.trim(),
    };
  }
}

/// Payload for `PATCH /applications/{id}/resubmit`.
@immutable
class ResubmitApplicationInput {
  const ResubmitApplicationInput({
    this.rawInput,
    this.applicantName,
    this.phone,
    this.locationText,
    this.crisisType,
    this.familySize,
    this.incomeMonthly,
    this.description,
    this.clarificationNote,
  });

  final String? rawInput;
  final String? applicantName;
  final String? phone;
  final String? locationText;
  final CrisisType? crisisType;
  final int? familySize;
  final int? incomeMonthly;
  final String? description;
  final String? clarificationNote;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      if (rawInput != null && rawInput!.trim().isNotEmpty)
        'raw_input': rawInput!.trim(),
      if (applicantName != null && applicantName!.trim().isNotEmpty)
        'applicant_name': applicantName!.trim(),
      if (phone != null && phone!.trim().isNotEmpty) 'phone': phone!.trim(),
      if (locationText != null && locationText!.trim().isNotEmpty)
        'location_text': locationText!.trim(),
      if (crisisType != null) 'crisis_type': crisisType!.toApi(),
      if (familySize != null) 'family_size': familySize,
      if (incomeMonthly != null) 'income_monthly': incomeMonthly,
      if (description != null && description!.trim().isNotEmpty)
        'description': description!.trim(),
      if (clarificationNote != null && clarificationNote!.trim().isNotEmpty)
        'clarification_note': clarificationNote!.trim(),
    };
  }
}
