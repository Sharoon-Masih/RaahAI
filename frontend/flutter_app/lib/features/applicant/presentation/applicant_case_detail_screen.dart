import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/app_exception.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_theme_extension.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_snackbar.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/error_state.dart';
import '../../../core/widgets/phone_link.dart';
import '../../../core/widgets/section_header.dart';
import '../../../core/widgets/skeleton_box.dart';
import '../../../core/widgets/status_chip.dart';
import '../../../core/widgets/timeline_view.dart';
import '../application/case_detail_controller.dart';
import '../data/models/application_enums.dart';
import '../data/models/application_models.dart';

/// Applicant Case Detail screen (`/applicant/cases/:id`).
/// Polls every 6 seconds while `SUBMITTED` or `AI_PROCESSING` and stops when settled.
class ApplicantCaseDetailScreen extends ConsumerStatefulWidget {
  const ApplicantCaseDetailScreen({
    super.key,
    required this.applicationId,
  });

  final String applicationId;

  @override
  ConsumerState<ApplicantCaseDetailScreen> createState() =>
      _ApplicantCaseDetailScreenState();
}

class _ApplicantCaseDetailScreenState
    extends ConsumerState<ApplicantCaseDetailScreen> {
  late final AppLifecycleListener _lifecycleListener;

  @override
  void initState() {
    super.initState();
    _lifecycleListener = AppLifecycleListener(
      onResume: () {
        if (mounted) {
          ref
              .read(
                applicantCaseDetailControllerProvider(widget.applicationId)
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
            applicantCaseDetailControllerProvider(widget.applicationId)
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
      applicantCaseDetailControllerProvider(widget.applicationId),
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(state.detail?.ticketId ?? 'Case Details'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh',
            onPressed: () => ref
                .read(
                  applicantCaseDetailControllerProvider(widget.applicationId)
                      .notifier,
                )
                .load(showLoading: false),
          ),
        ],
      ),
      body: SafeArea(
        child: _buildBody(context, state),
      ),
    );
  }

  Widget _buildBody(BuildContext context, ApplicantCaseDetailState state) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;

    if (state.isLoading && state.detail == null) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Column(
          children: [
            SkeletonCard(height: 110),
            SizedBox(height: 12),
            SkeletonCard(height: 180),
            SizedBox(height: 12),
            SkeletonCard(height: 140),
          ],
        ),
      );
    }

    if (state.error != null && state.detail == null) {
      final err = state.error!;
      if (err is ForbiddenException || err is NotFoundException) {
        return EmptyState(
          icon: err is ForbiddenException
              ? Icons.lock_outline_rounded
              : Icons.search_off_rounded,
          title: err is ForbiddenException
              ? 'Access Denied'
              : 'Case Not Found',
          message: err is ForbiddenException
              ? 'You do not have permission to view this case.'
              : 'This case was not found or belongs to another account.',
          actionLabel: 'Back to My Cases',
          onActionPressed: () => context.go(AppRoutes.applicantCases),
        );
      }
      return ErrorState(
        message: err.message,
        onRetry: () => ref
            .read(
              applicantCaseDetailControllerProvider(widget.applicationId)
                  .notifier,
            )
            .load(),
      );
    }

    final detail = state.detail;
    if (detail == null) {
      return EmptyState(
        title: 'Case not found',
        message: 'We could not find details for this application.',
        actionLabel: 'Back to My Cases',
        onActionPressed: () => context.go(AppRoutes.applicantCases),
      );
    }

    final isAiPending = detail.workflowStatus == WorkflowStatus.submitted ||
        detail.workflowStatus == WorkflowStatus.aiProcessing;
    final volunteerName =
        detail.activeDispatch?.volunteerName ?? detail.assignedVolunteerName;
    final volunteerPhone = detail.activeDispatch?.volunteerPhone;

    return RefreshIndicator(
      onRefresh: () => ref
          .read(
            applicantCaseDetailControllerProvider(widget.applicationId)
                .notifier,
          )
          .load(showLoading: false),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            children: [
              // Header Card with Ticket ID & Status Chip
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: appTheme.borderColor),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              Flexible(
                                child: Hero(
                                  tag: 'case-ticket-${detail.ticketId}',
                                  child: Material(
                                    type: MaterialType.transparency,
                                    child: SelectableText(
                                      detail.ticketId,
                                      style: theme.textTheme.titleMedium?.copyWith(
                                        fontWeight: FontWeight.w800,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.copy_rounded, size: 16),
                                tooltip: 'Copy ticket ID',
                                visualDensity: VisualDensity.compact,
                                onPressed: () {
                                  Clipboard.setData(
                                    ClipboardData(text: detail.ticketId),
                                  );
                                  AppSnackbar.showSuccess(
                                    context,
                                    'Ticket ID copied.',
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                        StatusChip(status: detail.workflowStatus.toApi()),
                      ],
                    ),
                    if (isAiPending) ...[
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: appTheme.aiAccent,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Our AI is reviewing your request. This page updates automatically.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: appTheme.aiAccent,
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

              // Objection Raised Banner
              if (detail.workflowStatus == WorkflowStatus.objectionRaised) ...[
                const SizedBox(height: 16),
                _ObjectionBanner(
                  source: detail.objectionSource,
                  reasons: detail.objectionReasons,
                  onUpdatePressed: () => context.go(
                    AppRoutes.applicantCaseResubmitPath(detail.id),
                  ),
                ),
              ],

              // Rejection Reason Card
              if (detail.workflowStatus == WorkflowStatus.rejected) ...[
                const SizedBox(height: 16),
                _RejectionCard(reason: detail.rejectionReason),
              ],

              // Completion Card
              if (detail.workflowStatus == WorkflowStatus.completed) ...[
                const SizedBox(height: 16),
                _CompletionCard(dispatch: detail.activeDispatch),
              ],

              // Assigned Volunteer Card
              if (volunteerName != null && volunteerName.trim().isNotEmpty) ...[
                const SizedBox(height: 16),
                _VolunteerAssignedCard(
                  name: volunteerName,
                  phone: volunteerPhone,
                ),
              ],

              // Application Summary
              const SizedBox(height: 20),
              const SectionHeader(title: 'Application Summary'),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: appTheme.borderColor),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _InfoRow(
                      label: 'Crisis type',
                      value: detail.crisisType?.displayLabel ?? 'Pending classification',
                    ),
                    _InfoRow(
                      label: 'Location',
                      value: detail.locationNormalized ??
                          detail.locationRaw ??
                          'Not specified',
                    ),
                    _InfoRow(
                      label: 'Family size',
                      value: '${detail.familySize}',
                    ),
                    _InfoRow(
                      label: 'Monthly income',
                      value: 'PKR ${detail.incomeMonthly}',
                    ),
                    if (detail.descriptionOriginal.trim().isNotEmpty) ...[
                      const Divider(height: 20),
                      Text(
                        'Your request details',
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        detail.descriptionOriginal,
                        style: theme.textTheme.bodyMedium,
                      ),
                    ],
                  ],
                ),
              ),

              // Status Timeline from status_logs
              if (detail.statusLogs.isNotEmpty) ...[
                const SizedBox(height: 20),
                const SectionHeader(title: 'Status Timeline'),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: appTheme.borderColor),
                  ),
                  child: TimelineView(
                    entries: detail.statusLogs
                        .map(
                          (log) => TimelineEntry(
                            status: log.toStatus,
                            timestamp: log.createdAt.toLocal(),
                            description: log.note,
                          ),
                        )
                        .toList(),
                  ),
                ),
              ],
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}

class _ObjectionBanner extends StatelessWidget {
  const _ObjectionBanner({
    required this.source,
    required this.reasons,
    required this.onUpdatePressed,
  });

  final ObjectionSource? source;
  final List<String> reasons;
  final VoidCallback onUpdatePressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;
    final danger = appTheme.statusObjectionRaised;
    final sourceLabel = source == ObjectionSource.reception
        ? 'Raised by the Reception team'
        : 'Raised by our AI review';

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: danger.withOpacity(0.08),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: danger.withOpacity(0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.edit_note_rounded, color: danger),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Needs your update',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: danger,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            sourceLabel,
            style: theme.textTheme.labelMedium?.copyWith(
              color: danger,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (reasons.isNotEmpty) ...[
            const SizedBox(height: 10),
            ...reasons.map(
              (r) => Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('• ', style: TextStyle(color: danger)),
                    Expanded(
                      child: Text(r, style: theme.textTheme.bodyMedium),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          AppButton(
            label: 'Update my application',
            icon: Icons.edit_rounded,
            variant: AppButtonVariant.danger,
            onPressed: onUpdatePressed,
          ),
        ],
      ),
    );
  }
}

class _VolunteerAssignedCard extends StatelessWidget {
  const _VolunteerAssignedCard({
    required this.name,
    this.phone,
  });

  final String name;
  final String? phone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: theme.colorScheme.primary.withOpacity(0.35)),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: appTheme.primarySoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              Icons.person_pin_circle_outlined,
              color: theme.colorScheme.primary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Assigned Volunteer',
                  style: theme.textTheme.labelSmall,
                ),
                Text(
                  name,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (phone != null && phone!.trim().isNotEmpty) ...[
                  const SizedBox(height: 4),
                  PhoneLink(phoneNumber: phone!, showWhatsApp: true),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RejectionCard extends StatelessWidget {
  const _RejectionCard({this.reason});

  final String? reason;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: appTheme.statusRejected.withOpacity(0.08),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: appTheme.statusRejected.withOpacity(0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.block_flipped, color: appTheme.statusRejected),
              const SizedBox(width: 8),
              Text(
                'Application Not Approved',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: appTheme.statusRejected,
                ),
              ),
            ],
          ),
          if (reason != null && reason!.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(reason!, style: theme.textTheme.bodyMedium),
          ],
        ],
      ),
    );
  }
}

class _CompletionCard extends StatelessWidget {
  const _CompletionCard({this.dispatch});

  final DispatchSummary? dispatch;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: appTheme.statusCompleted.withOpacity(0.08),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: appTheme.statusCompleted.withOpacity(0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.done_all_rounded, color: appTheme.statusCompleted),
              const SizedBox(width: 8),
              Text(
                'Assistance Completed',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: appTheme.statusCompleted,
                ),
              ),
            ],
          ),
          if (dispatch?.deliveryNote != null &&
              dispatch!.deliveryNote!.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              dispatch!.deliveryNote!,
              style: theme.textTheme.bodyMedium,
            ),
          ],
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: Text(value, style: theme.textTheme.bodyMedium),
          ),
        ],
      ),
    );
  }
}
