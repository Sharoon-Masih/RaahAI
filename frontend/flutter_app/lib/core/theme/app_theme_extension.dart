import 'package:flutter/material.dart';
import 'app_colors.dart';

/// Custom theme extension for status colors, severity levels, AI accent, and gradients.
/// Reference: Build Plan Section 3.
@immutable
class AppThemeExtension extends ThemeExtension<AppThemeExtension> {
  const AppThemeExtension({
    required this.statusSubmitted,
    required this.statusAiProcessing,
    required this.statusPendingReview,
    required this.statusObjectionRaised,
    required this.statusApproved,
    required this.statusAssigned,
    required this.statusInProgress,
    required this.statusDeliverySubmitted,
    required this.statusCompleted,
    required this.statusRejected,
    required this.statusAiFailed,
    required this.severityLow,
    required this.severityMedium,
    required this.severityHigh,
    required this.severityCritical,
    required this.aiAccent,
    required this.primarySoft,
    required this.primaryDeep,
    required this.borderColor,
    required this.heroGradient,
    required this.cardShadow,
    required this.elevatedShadow,
  });

  final Color statusSubmitted;
  final Color statusAiProcessing;
  final Color statusPendingReview;
  final Color statusObjectionRaised;
  final Color statusApproved;
  final Color statusAssigned;
  final Color statusInProgress;
  final Color statusDeliverySubmitted;
  final Color statusCompleted;
  final Color statusRejected;
  final Color statusAiFailed;

  final Color severityLow;
  final Color severityMedium;
  final Color severityHigh;
  final Color severityCritical;

  final Color aiAccent;
  final Color primarySoft;
  final Color primaryDeep;
  final Color borderColor;
  final LinearGradient heroGradient;
  final List<BoxShadow> cardShadow;
  final List<BoxShadow> elevatedShadow;

  /// Light theme tokens instance.
  static const AppThemeExtension light = AppThemeExtension(
    statusSubmitted: AppColors.infoLight,
    statusAiProcessing: AppColors.aiLight,
    statusPendingReview: AppColors.warningLight,
    statusObjectionRaised: AppColors.dangerLight,
    statusApproved: AppColors.successLight,
    statusAssigned: AppColors.primaryLight,
    statusInProgress: AppColors.primaryLight,
    statusDeliverySubmitted: AppColors.accentLight,
    statusCompleted: AppColors.successLight,
    statusRejected: Color(0xFF6B7280), // neutral-red / muted
    statusAiFailed: Color(0xFF64748B),
    severityLow: AppColors.severityLow,
    severityMedium: AppColors.severityMedium,
    severityHigh: AppColors.severityHigh,
    severityCritical: AppColors.severityCritical,
    aiAccent: AppColors.aiLight,
    primarySoft: AppColors.primarySoftLight,
    primaryDeep: AppColors.primaryDeepLight,
    borderColor: AppColors.borderLight,
    heroGradient: AppColors.heroGradient,
    cardShadow: [
      BoxShadow(
        color: Color(0x0A000000),
        blurRadius: 24,
        offset: Offset(0, 8),
      ),
    ],
    elevatedShadow: [
      BoxShadow(
        color: Color(0x1F000000),
        blurRadius: 24,
        offset: Offset(0, 8),
      ),
    ],
  );

  /// Dark theme tokens instance.
  static const AppThemeExtension dark = AppThemeExtension(
    statusSubmitted: AppColors.infoDark,
    statusAiProcessing: AppColors.aiDark,
    statusPendingReview: AppColors.warningDark,
    statusObjectionRaised: AppColors.dangerDark,
    statusApproved: AppColors.successDark,
    statusAssigned: AppColors.primaryDark,
    statusInProgress: AppColors.primaryDark,
    statusDeliverySubmitted: AppColors.accentDark,
    statusCompleted: AppColors.successDark,
    statusRejected: Color(0xFF9CA3AF),
    statusAiFailed: Color(0xFF94A3B8),
    severityLow: AppColors.severityLow,
    severityMedium: AppColors.severityMedium,
    severityHigh: AppColors.severityHigh,
    severityCritical: AppColors.severityCritical,
    aiAccent: AppColors.aiDark,
    primarySoft: AppColors.primarySoftDark,
    primaryDeep: AppColors.primaryDeepDark,
    borderColor: AppColors.borderDark,
    heroGradient: AppColors.heroGradient,
    cardShadow: [
      BoxShadow(
        color: Color(0x0AFFFFFF),
        blurRadius: 16,
        offset: Offset(0, 2),
      ),
    ],
    elevatedShadow: [
      BoxShadow(
        color: Color(0x14FFFFFF),
        blurRadius: 20,
        offset: Offset(0, 4),
      ),
    ],
  );

  /// Color lookup for WorkflowStatus string.
  Color getStatusColor(String? status) {
    switch (status?.toUpperCase()) {
      case 'SUBMITTED':
        return statusSubmitted;
      case 'AI_PROCESSING':
        return statusAiProcessing;
      case 'PENDING_REVIEW':
        return statusPendingReview;
      case 'OBJECTION_RAISED':
        return statusObjectionRaised;
      case 'APPROVED':
        return statusApproved;
      case 'ASSIGNED':
        return statusAssigned;
      case 'IN_PROGRESS':
        return statusInProgress;
      case 'DELIVERY_SUBMITTED':
        return statusDeliverySubmitted;
      case 'COMPLETED':
        return statusCompleted;
      case 'REJECTED':
        return statusRejected;
      case 'AI_FAILED':
        return statusAiFailed;
      default:
        return borderColor;
    }
  }

  /// Icon lookup for WorkflowStatus string (Section 3).
  IconData getStatusIcon(String? status) {
    switch (status?.toUpperCase()) {
      case 'SUBMITTED':
        return Icons.inbox_outlined;
      case 'AI_PROCESSING':
        return Icons.auto_awesome;
      case 'PENDING_REVIEW':
        return Icons.hourglass_top_rounded;
      case 'OBJECTION_RAISED':
        return Icons.edit_note_rounded;
      case 'APPROVED':
        return Icons.check_circle_outline_rounded;
      case 'ASSIGNED':
        return Icons.person_pin_circle_outlined;
      case 'IN_PROGRESS':
        return Icons.local_shipping_outlined;
      case 'DELIVERY_SUBMITTED':
        return Icons.verified_outlined;
      case 'COMPLETED':
        return Icons.done_all_rounded;
      case 'REJECTED':
        return Icons.block_flipped;
      case 'AI_FAILED':
        return Icons.warning_amber_rounded;
      default:
        return Icons.info_outline;
    }
  }

  /// Label lookup for WorkflowStatus string (Section 3 table).
  String getStatusLabel(String? status, {bool applicantFacing = true}) {
    switch (status?.toUpperCase()) {
      case 'SUBMITTED':
        return applicantFacing ? 'Received' : 'Submitted';
      case 'AI_PROCESSING':
        return applicantFacing ? 'Being reviewed by AI' : 'AI Processing';
      case 'PENDING_REVIEW':
        return applicantFacing ? 'Waiting for team review' : 'Pending Review';
      case 'OBJECTION_RAISED':
        return applicantFacing ? 'Needs your update' : 'Objection Raised';
      case 'APPROVED':
        return applicantFacing ? 'Approved' : 'Approved';
      case 'ASSIGNED':
        return applicantFacing ? 'Volunteer assigned' : 'Assigned';
      case 'IN_PROGRESS':
        return applicantFacing ? 'Help on the way' : 'In Progress';
      case 'DELIVERY_SUBMITTED':
        return applicantFacing ? 'Delivered, being verified' : 'Delivery Submitted';
      case 'COMPLETED':
        return applicantFacing ? 'Completed' : 'Completed';
      case 'REJECTED':
        return applicantFacing ? 'Not approved' : 'Rejected';
      case 'AI_FAILED':
        return applicantFacing ? 'Review delayed' : 'AI Failed';
      default:
        return status ?? 'Unknown';
    }
  }

  /// Color lookup for SeverityLevel string.
  Color getSeverityColor(String? level) {
    switch (level?.toUpperCase()) {
      case 'LOW':
        return severityLow;
      case 'MEDIUM':
        return severityMedium;
      case 'HIGH':
        return severityHigh;
      case 'CRITICAL':
        return severityCritical;
      default:
        return borderColor;
    }
  }

  /// Icon lookup for SeverityLevel string.
  IconData getSeverityIcon(String? level) {
    switch (level?.toUpperCase()) {
      case 'LOW':
        return Icons.info_outline;
      case 'MEDIUM':
        return Icons.warning_amber_rounded;
      case 'HIGH':
        return Icons.error_outline_rounded;
      case 'CRITICAL':
        return Icons.local_fire_department_rounded;
      default:
        return Icons.help_outline;
    }
  }

  @override
  AppThemeExtension copyWith({
    Color? statusSubmitted,
    Color? statusAiProcessing,
    Color? statusPendingReview,
    Color? statusObjectionRaised,
    Color? statusApproved,
    Color? statusAssigned,
    Color? statusInProgress,
    Color? statusDeliverySubmitted,
    Color? statusCompleted,
    Color? statusRejected,
    Color? statusAiFailed,
    Color? severityLow,
    Color? severityMedium,
    Color? severityHigh,
    Color? severityCritical,
    Color? aiAccent,
    Color? primarySoft,
    Color? primaryDeep,
    Color? borderColor,
    LinearGradient? heroGradient,
    List<BoxShadow>? cardShadow,
    List<BoxShadow>? elevatedShadow,
  }) {
    return AppThemeExtension(
      statusSubmitted: statusSubmitted ?? this.statusSubmitted,
      statusAiProcessing: statusAiProcessing ?? this.statusAiProcessing,
      statusPendingReview: statusPendingReview ?? this.statusPendingReview,
      statusObjectionRaised: statusObjectionRaised ?? this.statusObjectionRaised,
      statusApproved: statusApproved ?? this.statusApproved,
      statusAssigned: statusAssigned ?? this.statusAssigned,
      statusInProgress: statusInProgress ?? this.statusInProgress,
      statusDeliverySubmitted: statusDeliverySubmitted ?? this.statusDeliverySubmitted,
      statusCompleted: statusCompleted ?? this.statusCompleted,
      statusRejected: statusRejected ?? this.statusRejected,
      statusAiFailed: statusAiFailed ?? this.statusAiFailed,
      severityLow: severityLow ?? this.severityLow,
      severityMedium: severityMedium ?? this.severityMedium,
      severityHigh: severityHigh ?? this.severityHigh,
      severityCritical: severityCritical ?? this.severityCritical,
      aiAccent: aiAccent ?? this.aiAccent,
      primarySoft: primarySoft ?? this.primarySoft,
      primaryDeep: primaryDeep ?? this.primaryDeep,
      borderColor: borderColor ?? this.borderColor,
      heroGradient: heroGradient ?? this.heroGradient,
      cardShadow: cardShadow ?? this.cardShadow,
      elevatedShadow: elevatedShadow ?? this.elevatedShadow,
    );
  }

  @override
  AppThemeExtension lerp(ThemeExtension<AppThemeExtension>? other, double t) {
    if (other is! AppThemeExtension) return this;
    return AppThemeExtension(
      statusSubmitted: Color.lerp(statusSubmitted, other.statusSubmitted, t)!,
      statusAiProcessing: Color.lerp(statusAiProcessing, other.statusAiProcessing, t)!,
      statusPendingReview: Color.lerp(statusPendingReview, other.statusPendingReview, t)!,
      statusObjectionRaised: Color.lerp(statusObjectionRaised, other.statusObjectionRaised, t)!,
      statusApproved: Color.lerp(statusApproved, other.statusApproved, t)!,
      statusAssigned: Color.lerp(statusAssigned, other.statusAssigned, t)!,
      statusInProgress: Color.lerp(statusInProgress, other.statusInProgress, t)!,
      statusDeliverySubmitted: Color.lerp(statusDeliverySubmitted, other.statusDeliverySubmitted, t)!,
      statusCompleted: Color.lerp(statusCompleted, other.statusCompleted, t)!,
      statusRejected: Color.lerp(statusRejected, other.statusRejected, t)!,
      statusAiFailed: Color.lerp(statusAiFailed, other.statusAiFailed, t)!,
      severityLow: Color.lerp(severityLow, other.severityLow, t)!,
      severityMedium: Color.lerp(severityMedium, other.severityMedium, t)!,
      severityHigh: Color.lerp(severityHigh, other.severityHigh, t)!,
      severityCritical: Color.lerp(severityCritical, other.severityCritical, t)!,
      aiAccent: Color.lerp(aiAccent, other.aiAccent, t)!,
      primarySoft: Color.lerp(primarySoft, other.primarySoft, t)!,
      primaryDeep: Color.lerp(primaryDeep, other.primaryDeep, t)!,
      borderColor: Color.lerp(borderColor, other.borderColor, t)!,
      heroGradient: LinearGradient.lerp(heroGradient, other.heroGradient, t)!,
      cardShadow: t < 0.5 ? cardShadow : other.cardShadow,
      elevatedShadow: t < 0.5 ? elevatedShadow : other.elevatedShadow,
    );
  }
}

/// Helper extension on BuildContext for quick access to AppThemeExtension.
extension AppThemeContextExtension on BuildContext {
  AppThemeExtension get appTheme =>
      Theme.of(this).extension<AppThemeExtension>() ?? AppThemeExtension.light;
}
