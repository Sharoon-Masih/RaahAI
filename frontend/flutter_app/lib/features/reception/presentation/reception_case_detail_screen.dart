import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme_extension.dart';
import '../../../core/widgets/ai_card.dart';
import '../../../core/widgets/animated_checkmark.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_snackbar.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/error_state.dart';
import '../../../core/widgets/phone_link.dart';
import '../../../core/widgets/section_header.dart';
import '../../../core/widgets/severity_badge.dart';
import '../../../core/widgets/skeleton_box.dart';
import '../../../core/widgets/status_chip.dart';
import '../../../core/widgets/timeline_view.dart';
import '../../applicant/data/models/application_enums.dart';
import '../application/reception_case_detail_controller.dart';
import '../data/models/reception_models.dart';
import 'widgets/ai_trace_viewer_drawer.dart';
import 'widgets/reception_case_actions_sheet.dart';

/// Reception Case Detail screen (`/reception/cases/:id`).
/// Provides full administrative visibility into applicant details, AI assessment,
/// agent execution traces, dispatch records, activity timeline, and triage action flows.
class ReceptionCaseDetailScreen extends ConsumerStatefulWidget {
  const ReceptionCaseDetailScreen({
    super.key,
    required this.applicationId,
  });

  final String applicationId;

  @override
  ConsumerState<ReceptionCaseDetailScreen> createState() =>
      _ReceptionCaseDetailScreenState();
}

class _ReceptionCaseDetailScreenState
    extends ConsumerState<ReceptionCaseDetailScreen> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  late final AppLifecycleListener _lifecycleListener;

  @override
  void initState() {
    super.initState();
    _lifecycleListener = AppLifecycleListener(
      onResume: () {
        if (mounted) {
          ref
              .read(
                receptionCaseDetailControllerProvider(widget.applicationId)
                    .notifier,
              )
              .load(showLoading: false);
        }
      },
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref
          .read(
            receptionCaseDetailControllerProvider(widget.applicationId)
                .notifier,
          )
          .load();
    });
  }

  @override
  void dispose() {
    _lifecycleListener.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(
      receptionCaseDetailControllerProvider(widget.applicationId),
    );

    ref.listen<ReceptionCaseDetailState>(
      receptionCaseDetailControllerProvider(widget.applicationId),
      (prev, next) {
        if (next.actionSuccessMessage != null &&
            next.actionSuccessMessage != prev?.actionSuccessMessage) {
          AnimatedSuccessDialog.show(
            context: context,
            title: 'Action Completed',
            message: next.actionSuccessMessage!,
            autoDismiss: const Duration(milliseconds: 1400),
          );
        } else if (next.error != null &&
            next.detail != null &&
            next.error != prev?.error) {
          AppSnackbar.show(
            context,
            message: next.error!.message,
            type: AppSnackbarType.error,
          );
        }
      },
    );

    final detail = state.detail;
    final titleText = detail?.ticketId ?? 'Case Detail';

    return Scaffold(
      key: _scaffoldKey,
      appBar: AppBar(
        title: Text(
          titleText,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.account_tree_outlined),
            tooltip: 'View AI Pipeline Traces',
            onPressed: () => _openTraceDrawer(),
          ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh',
            onPressed: () => ref
                .read(
                  receptionCaseDetailControllerProvider(widget.applicationId)
                      .notifier,
                )
                .load(showLoading: false),
          ),
          PopupMenuButton<String>(
            tooltip: 'More actions',
            onSelected: (value) => _handleMenuAction(context, value, detail),
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: 'copy_ticket',
                child: Row(
                  children: [
                    Icon(Icons.copy_rounded, size: 18),
                    SizedBox(width: 8),
                    Text('Copy Ticket ID'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'copy_id',
                child: Row(
                  children: [
                    Icon(Icons.tag_rounded, size: 18),
                    SizedBox(width: 8),
                    Text('Copy Case UUID'),
                  ],
                ),
              ),
              const PopupMenuDivider(),
              const PopupMenuItem(
                value: 'requeue_ai',
                child: Row(
                  children: [
                    Icon(Icons.auto_awesome_rounded, size: 18),
                    SizedBox(width: 8),
                    Text('Re-run AI Pipeline'),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: _buildBody(context, state),
      ),
      endDrawer: AiTraceViewerDrawer(
        traces: detail?.agentTraces ?? const [],
        aiAssessment: detail?.aiAssessment,
        onClose: () => Navigator.of(context).maybePop(),
      ),
      bottomNavigationBar: detail != null
          ? _buildBottomActionBar(context, detail, state.isActionLoading)
          : null,
    );
  }

  Widget _buildBody(BuildContext context, ReceptionCaseDetailState state) {
    if (state.isLoading && state.detail == null) {
      return _buildSkeleton(context);
    }

    if (state.error != null && state.detail == null) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ErrorState(
            message: state.error!.message,
            onRetry: () => ref
                .read(
                  receptionCaseDetailControllerProvider(widget.applicationId)
                      .notifier,
                )
                .load(),
          ),
        ),
      );
    }

    final detail = state.detail;
    if (detail == null) {
      return const Center(
        child: EmptyState(
          title: 'Case not found',
          message: 'The requested humanitarian case could not be located.',
          icon: Icons.folder_off_outlined,
        ),
      );
    }

    final isProcessing =
        detail.workflowStatus == WorkflowStatus.submitted ||
        detail.workflowStatus == WorkflowStatus.aiProcessing;

    return RefreshIndicator(
      onRefresh: () => ref
          .read(
            receptionCaseDetailControllerProvider(widget.applicationId)
                .notifier,
          )
          .load(showLoading: false),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1000),
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            children: [
              // Top Status & Badge Bar
              _buildStatusHeader(context, detail),
              const SizedBox(height: 12),

              // Processing Live Banner
              if (isProcessing) ...[
                _buildProcessingBanner(context),
                const SizedBox(height: 12),
              ],

              // Card 1: Applicant Information
              _buildApplicantCard(context, detail),
              const SizedBox(height: 16),

              // Card 2: Crisis Needs & Intake Description
              _buildNeedDetailsCard(context, detail),
              const SizedBox(height: 16),

              // Card 3: AI Intelligence Assessment
              _buildAiAssessmentCard(context, detail),
              const SizedBox(height: 16),

              // Card 4: Active Dispatch Status (if present)
              if (detail.activeDispatch != null) ...[
                _buildActiveDispatchCard(context, detail),
                const SizedBox(height: 16),
              ],

              // Card 5: Review & Objections Banner (if present)
              if (_hasReviewNotes(detail)) ...[
                _buildReviewNotesCard(context, detail),
                const SizedBox(height: 16),
              ],

              // Card 6: Case Timeline & Audit Logs
              _buildTimelineCard(context, detail),
              const SizedBox(height: 32),
            ],
          ),
        ),
      ),
    );
  }

  // =========================================================================
  // SUB-SECTIONS
  // =========================================================================

  Widget _buildStatusHeader(
    BuildContext context,
    ReceptionCaseDetail detail,
  ) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;
    final summary = detail.summary;

    return Card(
      elevation: 0,
      color: theme.colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: appTheme.borderColor),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Hero(
                        tag: 'case-ticket-${summary.ticketId}',
                        child: Material(
                          type: MaterialType.transparency,
                          child: SelectableText(
                            summary.ticketId,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.copy_rounded, size: 16),
                        tooltip: 'Copy Ticket ID',
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        onPressed: () {
                          Clipboard.setData(
                            ClipboardData(text: summary.ticketId),
                          );
                          AppSnackbar.show(
                            context,
                            message: 'Ticket ID copied',
                            type: AppSnackbarType.info,
                          );
                        },
                      ),
                    ],
                  ),
                ),
                StatusChip(
                  status: summary.workflowStatus.toApi(),
                  applicantFacing: false,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SeverityBadge(
                  severity: summary.severityLevel ?? 'MEDIUM',
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    summary.submissionSource.toApi(),
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (summary.timeSensitivity != null) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: appTheme.statusSubmitted.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.schedule_rounded,
                          size: 13,
                          color: appTheme.statusSubmitted,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          summary.timeSensitivity!,
                          style: TextStyle(
                            color: appTheme.statusSubmitted,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProcessingBanner(BuildContext context) {
    final appTheme = context.appTheme;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: appTheme.aiAccent.withOpacity(0.1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: appTheme.aiAccent.withOpacity(0.35),
        ),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              valueColor: AlwaysStoppedAnimation<Color>(appTheme.aiAccent),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Autonomous AI pipeline is analyzing this case in background. Page updates automatically.',
              style: TextStyle(
                color: appTheme.aiAccent,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildApplicantCard(
    BuildContext context,
    ReceptionCaseDetail detail,
  ) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;
    final summary = detail.summary;
    final currencyFormatter = NumberFormat('#,##0');

    return Card(
      elevation: 0,
      color: theme.colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: appTheme.borderColor),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: theme.colorScheme.primary.withOpacity(0.12),
                  child: Icon(
                    Icons.person_rounded,
                    color: theme.colorScheme.primary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        summary.applicantName ?? 'Unnamed Applicant',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (summary.phone != null && summary.phone!.isNotEmpty)
                        PhoneLink(
                          phoneNumber: summary.phone!,
                          showWhatsApp: true,
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(height: 24),

            // Key metadata metrics
            Row(
              children: [
                Expanded(
                  child: _buildMetricTile(
                    context,
                    label: 'Family Size',
                    value: '${summary.familySize} members',
                    icon: Icons.group_outlined,
                  ),
                ),
                Expanded(
                  child: _buildMetricTile(
                    context,
                    label: 'Monthly Income',
                    value: summary.incomeMonthly == 0
                        ? 'Rs. 0 (No Income)'
                        : 'Rs. ${currencyFormatter.format(summary.incomeMonthly)}',
                    icon: Icons.payments_outlined,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Location
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.location_on_outlined,
                  size: 18,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        summary.locationNormalized ?? 'Location not specified',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (detail.locationRaw != null &&
                          detail.locationRaw != summary.locationNormalized) ...[
                        const SizedBox(height: 2),
                        Text(
                          'Raw: ${detail.locationRaw}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.textTheme.bodySmall?.color
                                ?.withOpacity(0.7),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Flags row
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (detail.hasChildren)
                  _buildFlagChip(
                    context,
                    label: 'Has Children',
                    icon: Icons.child_care_rounded,
                    color: Colors.blue,
                  ),
                if (detail.medicalEmergency)
                  _buildFlagChip(
                    context,
                    label: 'Medical Emergency',
                    icon: Icons.warning_rounded,
                    color: Colors.red,
                  ),
                if (detail.languageDetected != null)
                  _buildFlagChip(
                    context,
                    label: 'Lang: ${detail.languageDetected}',
                    icon: Icons.translate_rounded,
                    color: Colors.purple,
                  ),
              ],
            ),
            const Divider(height: 24),

            // Timestamps
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Submitted: ${DateFormat('dd MMM yyyy, HH:mm').format(summary.createdAt)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.textTheme.bodySmall?.color?.withOpacity(0.65),
                  ),
                ),
                Text(
                  'Updated: ${DateFormat('dd MMM, HH:mm').format(summary.updatedAt)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.textTheme.bodySmall?.color?.withOpacity(0.65),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMetricTile(
    BuildContext context, {
    required String label,
    required String value,
    required IconData icon,
  }) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(icon, size: 18, color: theme.colorScheme.primary),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.textTheme.labelSmall?.color?.withOpacity(0.7),
                ),
              ),
              Text(
                value,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildFlagChip(
    BuildContext context, {
    required String label,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNeedDetailsCard(
    BuildContext context,
    ReceptionCaseDetail detail,
  ) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;
    final summary = detail.summary;

    final originalDesc = detail.descriptionOriginal.isNotEmpty
        ? detail.descriptionOriginal
        : (summary.applicantName ?? '');

    return Card(
      elevation: 0,
      color: theme.colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: appTheme.borderColor),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.crisis_alert_rounded,
                  size: 20,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Text(
                  'Case Need & Intake Request',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    summary.crisisType?.name.toUpperCase() ?? 'GENERAL',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // Original statement
            Text(
              'Original Submission:',
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: theme.textTheme.labelSmall?.color?.withOpacity(0.7),
              ),
            ),
            const SizedBox(height: 6),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest.withOpacity(0.4),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: appTheme.borderColor),
              ),
              child: SelectableText(
                originalDesc,
                style: theme.textTheme.bodyMedium?.copyWith(height: 1.4),
              ),
            ),

            // English translation if present
            if (detail.descriptionEn.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                'English Translation (AI Translated):',
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: theme.textTheme.labelSmall?.color?.withOpacity(0.7),
                ),
              ),
              const SizedBox(height: 6),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: appTheme.aiAccent.withOpacity(0.06),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: appTheme.aiAccent.withOpacity(0.2),
                  ),
                ),
                child: SelectableText(
                  detail.descriptionEn,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontStyle: FontStyle.italic,
                    height: 1.4,
                  ),
                ),
              ),
            ],

            // Raw input expandable
            if (detail.rawInput.isNotEmpty) ...[
              const SizedBox(height: 10),
              Theme(
                data: theme.copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  childrenPadding: const EdgeInsets.only(top: 8),
                  leading: const Icon(Icons.code_rounded, size: 18),
                  title: Text(
                    'Raw Intake Form Data',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: SelectableText(
                        detail.rawInput,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildAiAssessmentCard(
    BuildContext context,
    ReceptionCaseDetail detail,
  ) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;
    final ai = detail.aiAssessment;

    if (ai == null) {
      return Card(
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: appTheme.borderColor),
        ),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              Icon(
                Icons.auto_awesome_outlined,
                size: 32,
                color: theme.disabledColor,
              ),
              const SizedBox(height: 8),
              Text(
                'AI Assessment Pending',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'The multi-agent intelligence pipeline has not processed this case yet.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => ref
                    .read(
                      receptionCaseDetailControllerProvider(
                        widget.applicationId,
                      ).notifier,
                    )
                    .requeueAi(),
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text('Trigger AI Analysis'),
              ),
            ],
          ),
        ),
      );
    }

    final score = ai.severityScore ?? detail.summary.severityScore ?? 0.0;

    return AICard(
      title: 'AI Intelligence Assessment',
      badgeText: ai.pipelineStatus,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: appTheme.aiAccent.withOpacity(0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              ai.pipelineStage,
              style: TextStyle(
                color: appTheme.aiAccent,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Severity & score summary row
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: appTheme.aiAccent.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  children: [
                    Text(
                      'AI SCORE',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: appTheme.aiAccent,
                      ),
                    ),
                    Text(
                      score.toStringAsFixed(1),
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        color: appTheme.aiAccent,
                      ),
                    ),
                    Text(
                      '/ 10',
                      style: TextStyle(
                        fontSize: 10,
                        color: theme.textTheme.bodySmall?.color?.withOpacity(0.6),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        SeverityBadge(
                          severity: ai.severityLevel ??
                              detail.summary.severityLevel ??
                              'MEDIUM',
                        ),
                        const SizedBox(width: 8),
                        if (ai.timeSensitivity != null) ...[
                          Text(
                            '• ${ai.timeSensitivity}',
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 6),
                    if (ai.delayConsequence != null) ...[
                      Text(
                        ai.delayConsequence!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.textTheme.bodySmall?.color
                              ?.withOpacity(0.8),
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Key insight quote
          if (ai.keyInsight != null && ai.keyInsight!.isNotEmpty) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: appTheme.aiAccent.withOpacity(0.06),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: appTheme.aiAccent.withOpacity(0.2),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.lightbulb_outline_rounded,
                    size: 18,
                    color: appTheme.aiAccent,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      ai.keyInsight!,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],

          // Recommended Action Plan
          if (ai.recommendedActionPlan != null &&
              ai.recommendedActionPlan!.isNotEmpty) ...[
            Text(
              'Recommended Action Plan:',
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              ai.recommendedActionPlan!,
              style: theme.textTheme.bodySmall?.copyWith(height: 1.4),
            ),
            const SizedBox(height: 12),
          ],

          // Recommended Resource & Volunteer profile
          if (ai.recommendedResource != null ||
              ai.recommendedVolunteerProfile != null) ...[
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest.withOpacity(0.5),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (ai.recommendedResource != null) ...[
                    Row(
                      children: [
                        const Icon(Icons.inventory_2_outlined, size: 15),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Resource: ${ai.recommendedResource}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (ai.recommendedVolunteerProfile != null) ...[
                    if (ai.recommendedResource != null) const SizedBox(height: 6),
                    Row(
                      children: [
                        const Icon(Icons.volunteer_activism_outlined, size: 15),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Volunteer Profile: ${ai.recommendedVolunteerProfile}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],

          // Scoring breakdown summary if present
          if (ai.scoringBreakdown != null) ...[
            _buildScoringBreakdown(context, ai.scoringBreakdown!),
            const SizedBox(height: 14),
          ],

          // Button to view traces (T5.5 AI Trace Viewer Drawer)
          AppButton(
            text: 'View AI Execution Traces (${detail.agentTraces.length} steps)',
            icon: Icons.account_tree_outlined,
            variant: AppButtonVariant.tonal,
            onPressed: () => _openTraceDrawer(),
          ),
        ],
      ),
    );
  }

  Widget _buildScoringBreakdown(
    BuildContext context,
    Map<String, dynamic> breakdown,
  ) {
    final theme = Theme.of(context);
    final additions = breakdown['additions'] as List?;
    final baseScore = breakdown['base_score'];

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withOpacity(0.3),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Deterministic Scoring Breakdown',
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (baseScore != null)
                Text(
                  'Base: $baseScore',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
            ],
          ),
          if (additions != null && additions.isNotEmpty) ...[
            const SizedBox(height: 6),
            ...additions.map((item) {
              if (item is Map) {
                final reason = item['reason'] ?? '';
                final pts = item['points'] ?? 0;
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    children: [
                      const Icon(Icons.add_circle_outline,
                          size: 13, color: Colors.green),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          reason.toString(),
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 11,
                          ),
                        ),
                      ),
                      Text(
                        '+$pts',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Colors.green,
                        ),
                      ),
                    ],
                  ),
                );
              }
              return const SizedBox.shrink();
            }),
          ],
        ],
      ),
    );
  }

  Widget _buildActiveDispatchCard(
    BuildContext context,
    ReceptionCaseDetail detail,
  ) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;
    final dispatch = detail.activeDispatch!;
    final vol = dispatch.volunteer;

    return Card(
      elevation: 0,
      color: theme.colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: appTheme.borderColor),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.local_shipping_outlined,
                  size: 20,
                  color: appTheme.statusAssigned,
                ),
                const SizedBox(width: 8),
                Text(
                  'Active Field Dispatch',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: appTheme.statusAssigned.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    dispatch.status.toUpperCase(),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: appTheme.statusAssigned,
                    ),
                  ),
                ),
              ],
            ),
            const Divider(height: 20),

            // Volunteer profile
            Row(
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: appTheme.statusAssigned.withOpacity(0.15),
                  child: Icon(
                    Icons.directions_run_rounded,
                    color: appTheme.statusAssigned,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        vol?.fullName ??
                            detail.summary.assignedVolunteerName ??
                            'Field Volunteer',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (vol?.phone != null)
                        PhoneLink(
                          phoneNumber: vol!.phone,
                          showWhatsApp: true,
                        ),
                    ],
                  ),
                ),
              ],
            ),

            if (dispatch.volunteerInstruction != null &&
                dispatch.volunteerInstruction!.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest.withOpacity(0.5),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  'Instructions: ${dispatch.volunteerInstruction}',
                  style: theme.textTheme.bodySmall,
                ),
              ),
            ],

            if (dispatch.deliveryNote != null &&
                dispatch.deliveryNote!.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.green.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.green.withOpacity(0.3)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Delivery Completion Note:',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: Colors.green,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      dispatch.deliveryNote!,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],

            if (dispatch.assignedAt != null) ...[
              const SizedBox(height: 12),
              Text(
                'Assigned at: ${DateFormat('dd MMM yyyy, HH:mm').format(dispatch.assignedAt!)}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.textTheme.bodySmall?.color?.withOpacity(0.65),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  bool _hasReviewNotes(ReceptionCaseDetail detail) {
    return detail.summary.objectionReasons.isNotEmpty ||
        (detail.adminNotes != null && detail.adminNotes!.isNotEmpty) ||
        (detail.rejectionReason != null && detail.rejectionReason!.isNotEmpty);
  }

  Widget _buildReviewNotesCard(
    BuildContext context,
    ReceptionCaseDetail detail,
  ) {
    final theme = Theme.of(context);
    final isRejected = detail.workflowStatus == WorkflowStatus.rejected;
    final color = isRejected ? Colors.red : Colors.orange;

    return Card(
      elevation: 0,
      color: theme.colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: color.withOpacity(0.4)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  isRejected
                      ? Icons.cancel_outlined
                      : Icons.warning_amber_rounded,
                  size: 20,
                  color: color,
                ),
                const SizedBox(width: 8),
                Text(
                  isRejected ? 'Rejection Record' : 'Objection & Review Notes',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            if (detail.rejectionReason != null &&
                detail.rejectionReason!.isNotEmpty) ...[
              Text(
                'Rejection Reason:',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                detail.rejectionReason!,
                style: theme.textTheme.bodySmall?.copyWith(height: 1.4),
              ),
              const SizedBox(height: 10),
            ],

            if (detail.summary.objectionReasons.isNotEmpty) ...[
              Text(
                'Raised Objections:',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              ...detail.summary.objectionReasons.map(
                (reason) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    children: [
                      const Icon(Icons.circle, size: 6, color: Colors.orange),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          reason,
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
            ],

            if (detail.adminNotes != null && detail.adminNotes!.isNotEmpty) ...[
              Text(
                'Internal Admin Notes:',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                detail.adminNotes!,
                style: theme.textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildTimelineCard(
    BuildContext context,
    ReceptionCaseDetail detail,
  ) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;

    final entries = detail.statusLogs.map((log) {
      return TimelineEntry(
        status: log.toStatus,
        timestamp: log.createdAt,
        title: appTheme.getStatusLabel(log.toStatus, applicantFacing: false),
        description: log.note,
        actor: log.changedById,
      );
    }).toList();

    // Fallback if logs are empty
    if (entries.isEmpty) {
      entries.add(
        TimelineEntry(
          status: detail.summary.workflowStatus.toApi(),
          timestamp: detail.summary.createdAt,
          title: 'Case Created',
          description: 'Submitted via ${detail.summary.submissionSource.toApi()}',
        ),
      );
    }

    return Card(
      elevation: 0,
      color: theme.colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: appTheme.borderColor),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SectionHeader(
              title: 'Activity History & Status Logs',
              subtitle: 'Full immutable audit trail of workflow state transitions',
            ),
            const SizedBox(height: 12),
            TimelineView(
              entries: entries,
              shrinkWrap: true,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSkeleton(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: const [
        SkeletonCard(height: 110),
        SizedBox(height: 16),
        SkeletonCard(height: 220),
        SizedBox(height: 16),
        SkeletonCard(height: 160),
        SizedBox(height: 16),
        SkeletonCard(height: 240),
      ],
    );
  }

  // =========================================================================
  // BOTTOM ACTION BAR
  // =========================================================================

  Widget _buildBottomActionBar(
    BuildContext context,
    ReceptionCaseDetail detail,
    bool isActionLoading,
  ) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;
    final status = detail.workflowStatus;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(
          top: BorderSide(color: appTheme.borderColor),
        ),
        boxShadow: appTheme.cardShadow,
      ),
      child: SafeArea(
        // heightFactor: 1 keeps the bar as tall as its buttons; a bare Center
        // would expand to the full height Scaffold offers its bottom bar.
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1000),
            child: _buildActionButtonsForStatus(
              context,
              detail,
              status,
              isActionLoading,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildActionButtonsForStatus(
    BuildContext context,
    ReceptionCaseDetail detail,
    WorkflowStatus status,
    bool isLoading,
  ) {
    switch (status) {
      case WorkflowStatus.pendingReview:
        return Row(
          children: [
            Expanded(
              child: AppButton(
                text: 'Approve',
                icon: Icons.check_circle_outline_rounded,
                variant: AppButtonVariant.gradientPrimary,
                isLoading: isLoading,
                onPressed: () => _openActionSheet(
                  context,
                  detail,
                  ReceptionActionType.approve,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: AppButton(
                text: 'Assign',
                icon: Icons.person_add_alt_1_outlined,
                variant: AppButtonVariant.tonal,
                isLoading: isLoading,
                onPressed: () => _openActionSheet(
                  context,
                  detail,
                  ReceptionActionType.assignVolunteer,
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              icon: const Icon(Icons.warning_amber_rounded),
              tooltip: 'Raise Objection',
              onPressed: () => _openActionSheet(
                context,
                detail,
                ReceptionActionType.raiseObjection,
              ),
            ),
            IconButton.outlined(
              icon: const Icon(Icons.close_rounded, color: Colors.red),
              tooltip: 'Reject Case',
              onPressed: () => _openActionSheet(
                context,
                detail,
                ReceptionActionType.reject,
              ),
            ),
          ],
        );

      case WorkflowStatus.approved:
        return Row(
          children: [
            Expanded(
              child: AppButton(
                text: 'Assign Volunteer',
                icon: Icons.person_add_alt_1_outlined,
                variant: AppButtonVariant.gradientPrimary,
                isLoading: isLoading,
                onPressed: () => _openActionSheet(
                  context,
                  detail,
                  ReceptionActionType.assignVolunteer,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: AppButton(
                text: 'Mark Complete',
                icon: Icons.task_alt_rounded,
                variant: AppButtonVariant.tonal,
                isLoading: isLoading,
                onPressed: () => _openActionSheet(
                  context,
                  detail,
                  ReceptionActionType.complete,
                ),
              ),
            ),
          ],
        );

      case WorkflowStatus.assigned:
      case WorkflowStatus.inProgress:
      case WorkflowStatus.deliverySubmitted:
        return Row(
          children: [
            Expanded(
              child: AppButton(
                text: 'Complete Case',
                icon: Icons.task_alt_rounded,
                variant: AppButtonVariant.gradientPrimary,
                isLoading: isLoading,
                onPressed: () => _openActionSheet(
                  context,
                  detail,
                  ReceptionActionType.complete,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: AppButton(
                text: 'Reopen / Reassign',
                icon: Icons.replay_rounded,
                variant: AppButtonVariant.tonal,
                isLoading: isLoading,
                onPressed: () => _openActionSheet(
                  context,
                  detail,
                  ReceptionActionType.reopen,
                ),
              ),
            ),
          ],
        );

      case WorkflowStatus.rejected:
      case WorkflowStatus.aiFailed:
        return AppButton(
          text: 'Reopen Case for Review',
          icon: Icons.replay_rounded,
          variant: AppButtonVariant.tonal,
          isLoading: isLoading,
          onPressed: () => _openActionSheet(
            context,
            detail,
            ReceptionActionType.reopen,
          ),
        );

      case WorkflowStatus.completed:
        return Row(
          children: [
            const Expanded(
              child: Text(
                'Case Completed & Verified',
                style: TextStyle(
                  color: Colors.green,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
              onPressed: () => _openActionSheet(
                context,
                detail,
                ReceptionActionType.reopen,
              ),
              icon: const Icon(Icons.replay_rounded, size: 16),
              label: const Text('Reopen'),
            ),
          ],
        );

      case WorkflowStatus.objectionRaised:
        return Row(
          children: [
            const Expanded(
              child: Text(
                'Awaiting Applicant Resubmission',
                style: TextStyle(
                  color: Colors.orange,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            AppButton(
              text: 'Override & Approve',
              fullWidth: false,
              variant: AppButtonVariant.tonal,
              isLoading: isLoading,
              onPressed: () => _openActionSheet(
                context,
                detail,
                ReceptionActionType.approve,
              ),
            ),
          ],
        );

      case WorkflowStatus.submitted:
      case WorkflowStatus.aiProcessing:
        return const Center(
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text(
              'Autonomous processing in progress...',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        );
    }
  }

  // =========================================================================
  // ACTION MODALS & DIALOGS
  // =========================================================================

  void _openActionSheet(
    BuildContext context,
    ReceptionCaseDetail detail,
    ReceptionActionType action,
  ) {
    ReceptionCaseActionsSheet.show(
      context,
      detail: detail,
      initialAction: action,
      onApprove: ({notes, volunteerId, volunteerInstruction, smsText}) => ref
          .read(
            receptionCaseDetailControllerProvider(widget.applicationId)
                .notifier,
          )
          .approve(
            notes: notes,
            volunteerId: volunteerId,
            instruction: volunteerInstruction,
            smsText: smsText,
          ),
      onAssignVolunteer: ({required volunteerId, instruction, smsText}) => ref
          .read(
            receptionCaseDetailControllerProvider(widget.applicationId)
                .notifier,
          )
          .assignVolunteer(
            volunteerId: volunteerId,
            instruction: instruction,
            smsText: smsText,
          ),
      onRaiseObjection: ({required reasons, adminNotes}) => ref
          .read(
            receptionCaseDetailControllerProvider(widget.applicationId)
                .notifier,
          )
          .raiseObjection(
            reasons: reasons,
            adminNotes: adminNotes,
          ),
      onReject: ({required reason, adminNotes}) => ref
          .read(
            receptionCaseDetailControllerProvider(widget.applicationId)
                .notifier,
          )
          .reject(
            reason: reason,
            adminNotes: adminNotes,
          ),
      onComplete: ({completionNote}) => ref
          .read(
            receptionCaseDetailControllerProvider(widget.applicationId)
                .notifier,
          )
          .complete(completionNote: completionNote),
      onReopen: ({required reason}) => ref
          .read(
            receptionCaseDetailControllerProvider(widget.applicationId)
                .notifier,
          )
          .reopen(reason: reason),
    );
  }

  void _openTraceDrawer() {
    _scaffoldKey.currentState?.openEndDrawer();
  }

  void _handleMenuAction(
    BuildContext context,
    String action,
    ReceptionCaseDetail? detail,
  ) {
    if (detail == null) return;

    switch (action) {
      case 'copy_ticket':
        Clipboard.setData(ClipboardData(text: detail.ticketId));
        AppSnackbar.show(
          context,
          message: 'Ticket ID copied: ${detail.ticketId}',
          type: AppSnackbarType.info,
        );
        break;
      case 'copy_id':
        Clipboard.setData(ClipboardData(text: detail.id));
        AppSnackbar.show(
          context,
          message: 'Case ID copied',
          type: AppSnackbarType.info,
        );
        break;
      case 'requeue_ai':
        ref
            .read(
              receptionCaseDetailControllerProvider(widget.applicationId)
                  .notifier,
            )
            .requeueAi();
        break;
    }
  }
}
