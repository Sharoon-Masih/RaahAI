import 'package:flutter/foundation.dart';

import '../../../core/router/app_routes.dart';

/// Parsed FCM push notification payload matching backend `notify_application_event`.
@immutable
class PushPayload {
  const PushPayload({
    this.eventType,
    this.applicationId,
    this.dispatchId,
    this.ticketId,
    this.workflowStatus,
    this.title,
    this.body,
  });

  final String? eventType;
  final String? applicationId;
  final String? dispatchId;
  final String? ticketId;
  final String? workflowStatus;
  final String? title;
  final String? body;

  factory PushPayload.fromData(
    Map<String, dynamic> data, {
    String? title,
    String? body,
  }) {
    String? readStr(String key) {
      final val = data[key]?.toString().trim();
      return (val == null || val.isEmpty) ? null : val;
    }

    return PushPayload(
      eventType: readStr('event_type')?.toUpperCase(),
      applicationId: readStr('application_id'),
      dispatchId: readStr('dispatch_id'),
      ticketId: readStr('ticket_id'),
      workflowStatus: readStr('workflow_status'),
      title: title ?? readStr('title'),
      body: body ?? readStr('body'),
    );
  }

  Map<String, dynamic> toDataMap() {
    return <String, dynamic>{
      if (eventType != null) 'event_type': eventType,
      if (applicationId != null) 'application_id': applicationId,
      if (dispatchId != null) 'dispatch_id': dispatchId,
      if (ticketId != null) 'ticket_id': ticketId,
      if (workflowStatus != null) 'workflow_status': workflowStatus,
    };
  }
}

/// Maps a [PushPayload] to its target deep-link route per Build Plan T3.3:
/// - Applicant events (`OBJECTION_RAISED`, `APPLICATION_APPROVED`,
///   `VOLUNTEER_ASSIGNED`, `APPLICATION_REJECTED`, `CASE_COMPLETED`)
///   -> `/applicant/cases/:id`
/// - Volunteer events (`TASK_ASSIGNED_TO_VOLUNTEER`, `TASK_REOPENED_FOR_VOLUNTEER`)
///   -> `/volunteer/tasks/:dispatchId`
/// - Staff/Reception events (`DELIVERY_SUBMITTED`, `AI_FAILED`)
///   -> `/reception/cases/:id`
/// - Fallback -> `/notifications`
String resolvePushDeepLink(PushPayload payload) {
  switch (payload.eventType) {
    case 'OBJECTION_RAISED':
    case 'APPLICATION_APPROVED':
    case 'VOLUNTEER_ASSIGNED':
    case 'APPLICATION_REJECTED':
    case 'CASE_COMPLETED':
      final appId = payload.applicationId;
      if (appId != null && appId.isNotEmpty) {
        return AppRoutes.applicantCaseDetailPath(appId);
      }
      return AppRoutes.notifications;

    case 'TASK_ASSIGNED_TO_VOLUNTEER':
    case 'TASK_REOPENED_FOR_VOLUNTEER':
      final dispatchId = payload.dispatchId;
      if (dispatchId != null && dispatchId.isNotEmpty) {
        return AppRoutes.volunteerTaskDetailPath(dispatchId);
      }
      return AppRoutes.notifications;

    case 'DELIVERY_SUBMITTED':
    case 'AI_FAILED':
      final appId = payload.applicationId;
      if (appId != null && appId.isNotEmpty) {
        return AppRoutes.receptionCaseDetailPath(appId);
      }
      return AppRoutes.notifications;

    default:
      return AppRoutes.notifications;
  }
}
