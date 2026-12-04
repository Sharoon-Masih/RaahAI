/// Workflow statuses matching RaahAI v2 backend `WorkflowStatus`.
enum WorkflowStatus {
  submitted,
  aiProcessing,
  pendingReview,
  objectionRaised,
  approved,
  assigned,
  inProgress,
  deliverySubmitted,
  completed,
  rejected,
  aiFailed;

  static WorkflowStatus fromApi(String? raw) {
    switch (raw?.toUpperCase().trim()) {
      case 'SUBMITTED':
        return WorkflowStatus.submitted;
      case 'AI_PROCESSING':
        return WorkflowStatus.aiProcessing;
      case 'PENDING_REVIEW':
        return WorkflowStatus.pendingReview;
      case 'OBJECTION_RAISED':
        return WorkflowStatus.objectionRaised;
      case 'APPROVED':
        return WorkflowStatus.approved;
      case 'ASSIGNED':
        return WorkflowStatus.assigned;
      case 'IN_PROGRESS':
        return WorkflowStatus.inProgress;
      case 'DELIVERY_SUBMITTED':
        return WorkflowStatus.deliverySubmitted;
      case 'COMPLETED':
        return WorkflowStatus.completed;
      case 'REJECTED':
        return WorkflowStatus.rejected;
      case 'AI_FAILED':
        return WorkflowStatus.aiFailed;
      default:
        return WorkflowStatus.submitted;
    }
  }

  String toApi() {
    switch (this) {
      case WorkflowStatus.submitted:
        return 'SUBMITTED';
      case WorkflowStatus.aiProcessing:
        return 'AI_PROCESSING';
      case WorkflowStatus.pendingReview:
        return 'PENDING_REVIEW';
      case WorkflowStatus.objectionRaised:
        return 'OBJECTION_RAISED';
      case WorkflowStatus.approved:
        return 'APPROVED';
      case WorkflowStatus.assigned:
        return 'ASSIGNED';
      case WorkflowStatus.inProgress:
        return 'IN_PROGRESS';
      case WorkflowStatus.deliverySubmitted:
        return 'DELIVERY_SUBMITTED';
      case WorkflowStatus.completed:
        return 'COMPLETED';
      case WorkflowStatus.rejected:
        return 'REJECTED';
      case WorkflowStatus.aiFailed:
        return 'AI_FAILED';
    }
  }
}

/// Submission source enum (`USER_APP` | `RECEPTION`).
enum SubmissionSource {
  userApp,
  reception;

  static SubmissionSource fromApi(String? raw) {
    switch (raw?.toUpperCase().trim()) {
      case 'RECEPTION':
        return SubmissionSource.reception;
      case 'USER_APP':
      default:
        return SubmissionSource.userApp;
    }
  }

  String toApi() =>
      this == SubmissionSource.reception ? 'RECEPTION' : 'USER_APP';
}

/// Objection source enum (`AI` | `RECEPTION`).
enum ObjectionSource {
  ai,
  reception;

  static ObjectionSource? fromApi(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    switch (raw.toUpperCase().trim()) {
      case 'AI':
        return ObjectionSource.ai;
      case 'RECEPTION':
        return ObjectionSource.reception;
      default:
        return null;
    }
  }

  String toApi() => this == ObjectionSource.ai ? 'AI' : 'RECEPTION';
}

/// Allowed crisis categories from RaahAI v2 contract.
enum CrisisType {
  food,
  medical,
  education,
  emergencyCash,
  floodRelief,
  shelter,
  other;

  static CrisisType? fromApi(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    switch (raw.toLowerCase().trim()) {
      case 'food':
        return CrisisType.food;
      case 'medical':
        return CrisisType.medical;
      case 'education':
        return CrisisType.education;
      case 'emergency_cash':
        return CrisisType.emergencyCash;
      case 'flood_relief':
        return CrisisType.floodRelief;
      case 'shelter':
        return CrisisType.shelter;
      case 'other':
        return CrisisType.other;
      default:
        return null;
    }
  }

  String toApi() {
    switch (this) {
      case CrisisType.food:
        return 'food';
      case CrisisType.medical:
        return 'medical';
      case CrisisType.education:
        return 'education';
      case CrisisType.emergencyCash:
        return 'emergency_cash';
      case CrisisType.floodRelief:
        return 'flood_relief';
      case CrisisType.shelter:
        return 'shelter';
      case CrisisType.other:
        return 'other';
    }
  }

  String get displayLabel {
    switch (this) {
      case CrisisType.food:
        return 'Food Ration';
      case CrisisType.medical:
        return 'Medical Aid';
      case CrisisType.education:
        return 'Education';
      case CrisisType.emergencyCash:
        return 'Emergency Cash';
      case CrisisType.floodRelief:
        return 'Flood Relief';
      case CrisisType.shelter:
        return 'Shelter';
      case CrisisType.other:
        return 'Other';
    }
  }
}
