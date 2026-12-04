/// Full AI pipeline assessment attached to a reception application detail.
class AiAssessment {
  const AiAssessment({
    required this.id,
    required this.applicationId,
    required this.pipelineStatus,
    required this.pipelineStage,
    this.validationStatus,
    this.validationReasons = const [],
    this.fraudSignals = const [],
    this.severityScore,
    this.severityLevel,
    this.timeSensitivity,
    this.keyInsight,
    this.scoringBreakdown,
    this.compoundCrisisDetected = false,
    this.delayConsequence,
    this.locationRiskFactor,
    this.recommendedActionPlan,
    this.recommendedResource,
    this.recommendedVolunteerProfile,
    this.recommendedVolunteerId,
    this.suggestedSmsDraft,
    this.stageErrors = const [],
    this.geminiCallsCount = 0,
    this.processedAt,
  });

  final String id;
  final String applicationId;
  final String pipelineStatus;
  final String pipelineStage;
  final String? validationStatus;
  final List<String> validationReasons;
  final List<String> fraudSignals;
  final double? severityScore;
  final String? severityLevel;
  final String? timeSensitivity;
  final String? keyInsight;
  final Map<String, dynamic>? scoringBreakdown;
  final bool compoundCrisisDetected;
  final String? delayConsequence;
  final String? locationRiskFactor;
  final String? recommendedActionPlan;
  final String? recommendedResource;
  final String? recommendedVolunteerProfile;
  final String? recommendedVolunteerId;
  final String? suggestedSmsDraft;
  final List<String> stageErrors;
  final int geminiCallsCount;
  final DateTime? processedAt;

  factory AiAssessment.fromJson(Map<String, dynamic> json) {
    return AiAssessment(
      id: (json['id'] ?? '').toString(),
      applicationId: (json['application_id'] ?? '').toString(),
      pipelineStatus: (json['pipeline_status'] ?? '').toString(),
      pipelineStage: (json['pipeline_stage'] ?? '').toString(),
      validationStatus: json['validation_status']?.toString(),
      validationReasons: _stringList(json['validation_reasons']),
      fraudSignals: _stringList(json['fraud_signals']),
      severityScore: (json['severity_score'] as num?)?.toDouble(),
      severityLevel: json['severity_level']?.toString(),
      timeSensitivity: json['time_sensitivity']?.toString(),
      keyInsight: json['key_insight']?.toString(),
      scoringBreakdown: (json['scoring_breakdown'] as Map?)
          ?.cast<String, dynamic>(),
      compoundCrisisDetected:
          json['compound_crisis_detected'] as bool? ?? false,
      delayConsequence: json['delay_consequence']?.toString(),
      locationRiskFactor: json['location_risk_factor']?.toString(),
      recommendedActionPlan: json['recommended_action_plan']?.toString(),
      recommendedResource: json['recommended_resource']?.toString(),
      recommendedVolunteerProfile:
          json['recommended_volunteer_profile']?.toString(),
      recommendedVolunteerId: json['recommended_volunteer_id']?.toString(),
      suggestedSmsDraft: json['suggested_sms_draft']?.toString(),
      stageErrors: _stringList(json['stage_errors']),
      geminiCallsCount: (json['gemini_calls_count'] as num?)?.toInt() ?? 0,
      processedAt: _parseDate(json['processed_at']),
    );
  }
}

/// Single agent execution trace entry from `agent_traces`.
class AgentTrace {
  const AgentTrace({
    required this.id,
    required this.runNumber,
    required this.agentName,
    required this.action,
    required this.reasoning,
    this.toolCalls = const [],
    required this.outputSummary,
    this.createdAt,
  });

  final String id;
  final int runNumber;
  final String agentName;
  final String action;
  final String reasoning;
  final List<String> toolCalls;
  final String outputSummary;
  final DateTime? createdAt;

  factory AgentTrace.fromJson(Map<String, dynamic> json) {
    return AgentTrace(
      id: (json['id'] ?? '').toString(),
      runNumber: (json['run_number'] as num?)?.toInt() ?? 1,
      agentName: (json['agent_name'] ?? '').toString(),
      action: (json['action'] ?? '').toString(),
      reasoning: (json['reasoning'] ?? '').toString(),
      toolCalls: _stringList(json['tool_calls']),
      outputSummary: (json['output_summary'] ?? '').toString(),
      createdAt: _parseDate(json['created_at']),
    );
  }
}

List<String> _stringList(dynamic raw) {
  if (raw is! List) return const [];
  return raw.map((e) => e.toString()).toList(growable: false);
}

DateTime? _parseDate(dynamic value) {
  if (value == null) return null;
  return DateTime.tryParse(value.toString());
}
