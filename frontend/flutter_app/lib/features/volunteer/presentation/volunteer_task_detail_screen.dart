import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_theme_extension.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_snackbar.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/error_state.dart';
import '../../../core/widgets/phone_link.dart';
import '../../../core/widgets/severity_badge.dart';
import '../../../core/widgets/skeleton_box.dart';
import '../../../core/widgets/status_chip.dart';
import '../application/volunteer_task_detail_controller.dart';
import '../data/models/volunteer_task_models.dart';

/// Volunteer Task Detail screen (`/volunteer/tasks/:dispatchId`).
/// Displays reopened reason banner (when present), case summary, applicant contact
/// (tap to call & WhatsApp), address with "Open in Maps", highlighted volunteer
/// instructions, and primary "Start task" / "Submit proof" workflow actions.
class VolunteerTaskDetailScreen extends ConsumerStatefulWidget {
  const VolunteerTaskDetailScreen({
    super.key,
    required this.dispatchId,
  });

  final String dispatchId;

  @override
  ConsumerState<VolunteerTaskDetailScreen> createState() =>
      _VolunteerTaskDetailScreenState();
}

class _VolunteerTaskDetailScreenState
    extends ConsumerState<VolunteerTaskDetailScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final state =
          ref.read(volunteerTaskDetailControllerProvider(widget.dispatchId));
      if (state.task == null && !state.isLoading) {
        ref
            .read(volunteerTaskDetailControllerProvider(widget.dispatchId)
                .notifier)
            .load();
      }
    });
  }

  Future<void> _openInMaps(String address) async {
    final uri = Uri.https(
      'www.google.com',
      '/maps/search/',
      <String, String>{'api': '1', 'query': address},
    );
    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && mounted) {
        AppSnackbar.show(
          context,
          message: 'Could not open Maps application on this device.',
          type: AppSnackbarType.warning,
        );
      }
    } catch (_) {
      if (mounted) {
        AppSnackbar.show(
          context,
          message: 'Could not open Maps application on this device.',
          type: AppSnackbarType.warning,
        );
      }
    }
  }

  Future<void> _handleStartTask() async {
    final controller = ref.read(
      volunteerTaskDetailControllerProvider(widget.dispatchId).notifier,
    );
    final updated = await controller.startTask();
    if (!mounted) return;

    if (updated != null) {
      AppSnackbar.show(
        context,
        message: 'Task started! Status updated to In Progress.',
        type: AppSnackbarType.success,
      );
    } else {
      final err = ref
          .read(volunteerTaskDetailControllerProvider(widget.dispatchId))
          .actionError;
      if (err != null) {
        AppSnackbar.show(
          context,
          message: err.message,
          type: AppSnackbarType.error,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state =
        ref.watch(volunteerTaskDetailControllerProvider(widget.dispatchId));
    final task = state.task;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          task != null && task.ticketId.isNotEmpty
              ? 'Task #${task.ticketId}'
              : 'Task Detail',
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh task',
            onPressed: state.isLoading
                ? null
                : () => ref
                    .read(volunteerTaskDetailControllerProvider(widget.dispatchId)
                        .notifier)
                    .load(showLoading: false),
            icon: state.isLoading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh_rounded),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 800),
            child: _buildBody(context, state),
          ),
        ),
      ),
      bottomNavigationBar:
          task != null ? _buildBottomBar(context, task, state.isStarting) : null,
    );
  }

  Widget _buildBody(BuildContext context, VolunteerTaskDetailState state) {
    // 1. Loading State
    if (state.isLoading && state.task == null) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: const [
          SkeletonCard(height: 150),
          SizedBox(height: 12),
          SkeletonCard(height: 120),
          SizedBox(height: 12),
          SkeletonCard(height: 120),
          SizedBox(height: 12),
          SkeletonCard(height: 140),
        ],
      );
    }

    // 2. Error State
    if (state.error != null && state.task == null) {
      return ErrorState(
        message: state.error!.message,
        onRetry: () => ref
            .read(volunteerTaskDetailControllerProvider(widget.dispatchId)
                .notifier)
            .load(),
      );
    }

    // 3. Empty State
    final task = state.task;
    if (task == null) {
      return EmptyState(
        icon: Icons.assignment_late_outlined,
        title: 'Task not found',
        message: 'We could not load details for this assignment.',
        actionLabel: 'Retry',
        onActionPressed: () => ref
            .read(volunteerTaskDetailControllerProvider(widget.dispatchId)
                .notifier)
            .load(),
      );
    }

    // 4. Success State
    final hasReopen =
        task.reopenReason != null && task.reopenReason!.trim().isNotEmpty;

    return RefreshIndicator(
      onRefresh: () => ref
          .read(volunteerTaskDetailControllerProvider(widget.dispatchId)
              .notifier)
          .load(showLoading: false),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 104),
        children: [
          // Top Banner if Reopened by Reception
          if (hasReopen) ...[
            _ReopenBanner(
              reason: task.reopenReason!,
              canResubmit: task.isInProgress,
              onResubmit: () => context.go(
                AppRoutes.volunteerTaskSubmitPath(task.dispatchId),
              ),
            ),
            const SizedBox(height: 14),
          ],

          // Case Summary Card
          _CaseSummaryCard(task: task),
          const SizedBox(height: 12),

          // Applicant Name & Phone (Call & WhatsApp)
          _ApplicantContactCard(task: task),
          const SizedBox(height: 12),

          // Delivery Location + Open in Maps
          _LocationCard(
            location: task.location,
            onOpenMaps: task.location != null && task.location!.trim().isNotEmpty
                ? () => _openInMaps(task.location!)
                : null,
          ),
          const SizedBox(height: 12),

          // Highlighted Volunteer Instruction Card
          _VolunteerInstructionCard(task: task),
          const SizedBox(height: 12),

          // Activity Timestamps & Submitted Delivery Info (if applicable)
          _DeliveryActivityCard(task: task),
        ],
      ),
    );
  }

  Widget? _buildBottomBar(
    BuildContext context,
    VolunteerTask task,
    bool isStarting,
  ) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;
    final hasReopen =
        task.reopenReason != null && task.reopenReason!.trim().isNotEmpty;

    if (!task.canStart && !task.isInProgress) {
      return null;
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(
          top: BorderSide(
            color: appTheme.borderColor,
          ),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 800),
            child: task.canStart
                ? AppButton(
                    text: 'Start task',
                    icon: Icons.play_arrow_rounded,
                    variant: AppButtonVariant.gradientPrimary,
                    height: 52,
                    isLoading: isStarting,
                    onPressed: isStarting ? null : _handleStartTask,
                  )
                : AppButton(
                    text: hasReopen ? 'Resubmit proof' : 'Submit proof',
                    icon: Icons.upload_file_rounded,
                    variant: AppButtonVariant.gradientPrimary,
                    height: 52,
                    onPressed: () => context.go(
                      AppRoutes.volunteerTaskSubmitPath(task.dispatchId),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

/// Prominent banner displayed at the top when Reception reopens a task.
class _ReopenBanner extends StatelessWidget {
  const _ReopenBanner({
    required this.reason,
    required this.canResubmit,
    required this.onResubmit,
  });

  final String reason;
  final bool canResubmit;
  final VoidCallback onResubmit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;
    final danger = appTheme.statusObjectionRaised;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: danger.withOpacity(0.10),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: danger.withOpacity(0.45),
          width: 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.warning_amber_rounded, color: danger, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Reopened by Reception',
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: danger,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      reason,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurface,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (canResubmit) ...[
            const SizedBox(height: 12),
            AppButton(
              text: 'Resubmit proof',
              icon: Icons.upload_file_rounded,
              variant: AppButtonVariant.danger,
              height: 44,
              onPressed: onResubmit,
            ),
          ],
        ],
      ),
    );
  }
}

/// Card showing ticket ID, live status chip, severity badge, crisis type, and family size.
class _CaseSummaryCard extends StatelessWidget {
  const _CaseSummaryCard({required this.task});

  final VolunteerTask task;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;
    final displayTicket = task.ticketId.isNotEmpty
        ? task.ticketId
        : (task.dispatchId.length >= 8
            ? task.dispatchId.substring(0, 8)
            : task.dispatchId);

    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: appTheme.borderColor),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '#$displayTicket',
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                StatusChip(
                  status: task.dispatchStatus.toApi(),
                  applicantFacing: false,
                ),
                if (task.severityLevel != null)
                  SeverityBadge(severity: task.severityLevel!),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              'Case Summary',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                if (task.crisisType != null && task.crisisType!.isNotEmpty)
                  _MetaPill(
                    icon: Icons.category_outlined,
                    label: _formatCrisis(task.crisisType!),
                  ),
                _MetaPill(
                  icon: Icons.people_outline_rounded,
                  label: '${task.familySize} family member${task.familySize == 1 ? '' : 's'}',
                ),
                if (task.timeSensitivity != null &&
                    task.timeSensitivity!.isNotEmpty)
                  _MetaPill(
                    icon: Icons.bolt_rounded,
                    label: 'Urgency: ${task.timeSensitivity}',
                    color: task.timeSensitivity!.toUpperCase() == 'IMMEDIATE'
                        ? appTheme.severityCritical
                        : null,
                  ),
                if (task.severityScore != null)
                  _MetaPill(
                    icon: Icons.speed_rounded,
                    label:
                        'Severity score: ${task.severityScore!.toStringAsFixed(1)}/10',
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static String _formatCrisis(String raw) {
    switch (raw.toLowerCase().trim()) {
      case 'food':
        return 'Food Aid';
      case 'medical':
        return 'Medical Emergency';
      case 'education':
        return 'Education Support';
      case 'emergency_cash':
        return 'Emergency Cash';
      case 'flood_relief':
        return 'Flood Relief';
      default:
        return raw;
    }
  }
}

/// Card showing applicant name and phone with tap-to-call and WhatsApp actions.
class _ApplicantContactCard extends StatelessWidget {
  const _ApplicantContactCard({required this.task});

  final VolunteerTask task;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;
    final phone = task.applicantPhone?.trim() ?? '';

    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: appTheme.borderColor),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.person_outline_rounded,
                  size: 18,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Text(
                  'Applicant Contact',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              task.applicantName?.trim().isNotEmpty == true
                  ? task.applicantName!
                  : 'Applicant',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            if (phone.isNotEmpty)
              PhoneLink(
                phoneNumber: phone,
                showWhatsApp: true,
              )
            else
              Text(
                'Phone number not provided',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Card showing normalized address and an "Open in Maps" action button.
class _LocationCard extends StatelessWidget {
  const _LocationCard({
    required this.location,
    this.onOpenMaps,
  });

  final String? location;
  final VoidCallback? onOpenMaps;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;
    final hasAddress = location != null && location!.trim().isNotEmpty;

    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: appTheme.borderColor),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.location_on_outlined,
                  size: 18,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Text(
                  'Delivery Address',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              hasAddress ? location! : 'Address not specified',
              style: theme.textTheme.bodyMedium?.copyWith(
                height: 1.4,
                color: hasAddress
                    ? theme.colorScheme.onSurface
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (hasAddress && onOpenMaps != null) ...[
              const SizedBox(height: 12),
              AppButton(
                text: 'Open in Maps',
                icon: Icons.map_outlined,
                variant: AppButtonVariant.tonal,
                height: 44,
                onPressed: onOpenMaps,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Highlighted card emphasizing the volunteer instruction and resource plan.
class _VolunteerInstructionCard extends StatelessWidget {
  const _VolunteerInstructionCard({required this.task});

  final VolunteerTask task;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;
    final instruction = task.volunteerInstruction?.trim();
    final actionPlan = task.recommendedActionPlan?.trim();
    final resource = task.recommendedResource?.trim();

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: appTheme.primarySoft.withOpacity(0.55),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: theme.colorScheme.primary.withOpacity(0.35),
          width: 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  Icons.assignment_turned_in_outlined,
                  size: 18,
                  color: theme.colorScheme.primary,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                'Volunteer Instruction',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: theme.colorScheme.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            instruction?.isNotEmpty == true
                ? instruction!
                : (actionPlan?.isNotEmpty == true
                    ? actionPlan!
                    : 'Deliver the requested aid package safely and collect verification notes.'),
            style: theme.textTheme.bodyMedium?.copyWith(
              height: 1.45,
              fontWeight: FontWeight.w500,
            ),
          ),
          if (instruction?.isNotEmpty == true &&
              actionPlan?.isNotEmpty == true &&
              instruction != actionPlan) ...[
            const SizedBox(height: 12),
            Text(
              'Recommended Action Plan',
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              actionPlan!,
              style: theme.textTheme.bodySmall?.copyWith(height: 1.4),
            ),
          ],
          if (resource?.isNotEmpty == true) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: theme.colorScheme.surface.withOpacity(0.7),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: appTheme.borderColor),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.inventory_2_outlined,
                    size: 16,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Resource: $resource',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Shows dispatch progress timestamps and submitted proof/notes if present.
class _DeliveryActivityCard extends StatelessWidget {
  const _DeliveryActivityCard({required this.task});

  final VolunteerTask task;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;
    final fmt = DateFormat('d MMM yyyy, h:mm a');

    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: appTheme.borderColor),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Timeline & Delivery Status',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            _TimestampRow(
              label: 'Assigned',
              value: fmt.format(task.assignedAt.toLocal()),
            ),
            if (task.startedAt != null)
              _TimestampRow(
                label: 'Started',
                value: fmt.format(task.startedAt!.toLocal()),
              ),
            if (task.deliverySubmittedAt != null)
              _TimestampRow(
                label: 'Proof submitted',
                value: fmt.format(task.deliverySubmittedAt!.toLocal()),
              ),
            if (task.completedAt != null)
              _TimestampRow(
                label: 'Completed',
                value: fmt.format(task.completedAt!.toLocal()),
              ),
            if (task.deliveryNote != null &&
                task.deliveryNote!.trim().isNotEmpty) ...[
              const Divider(height: 20),
              Text(
                'Submitted Delivery Note',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                task.deliveryNote!,
                style: theme.textTheme.bodySmall?.copyWith(height: 1.4),
              ),
            ],
            if (task.isSubmitted) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: appTheme.statusDeliverySubmitted.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.hourglass_top_rounded,
                      size: 16,
                      color: appTheme.statusDeliverySubmitted,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Waiting for Reception verification.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: appTheme.statusDeliverySubmitted,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (task.isCompleted) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: appTheme.statusCompleted.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.done_all_rounded,
                      size: 16,
                      color: appTheme.statusCompleted,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Delivery completed and verified.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: appTheme.statusCompleted,
                          fontWeight: FontWeight.w600,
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
}

class _TimestampRow extends StatelessWidget {
  const _TimestampRow({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MetaPill extends StatelessWidget {
  const _MetaPill({
    required this.icon,
    required this.label,
    this.color,
  });

  final IconData icon;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final effective = color ?? theme.colorScheme.onSurfaceVariant;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: effective.withOpacity(0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: effective.withOpacity(0.22)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: effective),
          const SizedBox(width: 5),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: effective,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
