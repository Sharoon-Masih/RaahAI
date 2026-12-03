import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_theme_extension.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/error_state.dart';
import '../../../core/widgets/notification_bell.dart';
import '../../../core/widgets/section_header.dart';
import '../../../core/widgets/severity_badge.dart';
import '../../../core/widgets/skeleton_box.dart';
import '../../../core/widgets/stat_tile.dart';
import '../../../core/widgets/status_chip.dart';
import '../../auth/application/session_controller.dart';
import '../../notifications/application/notifications_controller.dart';
import '../application/volunteer_home_controller.dart';
import '../data/models/volunteer_task_models.dart';

/// Volunteer Home screen (`/volunteer/home`, mobile-first 360px).
class VolunteerHomeScreen extends ConsumerStatefulWidget {
  const VolunteerHomeScreen({super.key});

  @override
  ConsumerState<VolunteerHomeScreen> createState() =>
      _VolunteerHomeScreenState();
}

class _VolunteerHomeScreenState extends ConsumerState<VolunteerHomeScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final state = ref.read(volunteerHomeControllerProvider);
      if (state.tasks.isEmpty && !state.isLoading) {
        ref.read(volunteerHomeControllerProvider.notifier).load();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;
    final userName =
        ref.watch(sessionControllerProvider.select((s) => s.user?.fullName)) ??
            'Volunteer';
    final unreadCount = ref.watch(unreadNotificationsCountProvider);
    final state = ref.watch(volunteerHomeControllerProvider);

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () => ref
            .read(volunteerHomeControllerProvider.notifier)
            .load(showLoading: false),
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            // Gradient Header
            SliverToBoxAdapter(
              child: _VolunteerHeader(
                userName: userName,
                unreadCount: unreadCount,
                isRefreshing: state.isLoading,
                onRefresh: () => ref
                    .read(volunteerHomeControllerProvider.notifier)
                    .load(showLoading: false),
                onNotifications: () => context.go(AppRoutes.notifications),
              ),
            ),

            // Main Content Area
            SliverToBoxAdapter(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 800),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: _buildBody(context, theme, appTheme, state),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    ThemeData theme,
    AppThemeExtension appTheme,
    VolunteerHomeState state,
  ) {
    // 1. Loading State (initial fetch)
    if (state.isLoading && state.tasks.isEmpty) {
      return const Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: SkeletonCard(height: 88)),
              SizedBox(width: 8),
              Expanded(child: SkeletonCard(height: 88)),
              SizedBox(width: 8),
              Expanded(child: SkeletonCard(height: 88)),
            ],
          ),
          SizedBox(height: 20),
          SkeletonCard(height: 220),
          SizedBox(height: 16),
          SkeletonCard(height: 90),
          SizedBox(height: 8),
          SkeletonCard(height: 90),
        ],
      );
    }

    // 2. Error State
    if (state.error != null && state.tasks.isEmpty) {
      return ErrorState(
        message: state.error!.message,
        onRetry: () =>
            ref.read(volunteerHomeControllerProvider.notifier).load(),
      );
    }

    // 3. Empty State (no tasks assigned to this volunteer)
    if (state.tasks.isEmpty) {
      return EmptyState(
        icon: Icons.task_alt_rounded,
        title: 'No Tasks Assigned Yet',
        message:
            'You have no pending field dispatches. New aid assignments will appear here when assigned by the Reception desk.',
        actionLabel: 'Refresh Assignments',
        onActionPressed: () =>
            ref.read(volunteerHomeControllerProvider.notifier).load(),
      );
    }

    // 4. Success State
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Summary Tiles Row: Assigned, In Progress, Waiting for Verification
        _SummaryTilesRow(state: state),
        const SizedBox(height: 24),

        // Hero "Next Task" Section
        SectionHeader(
          title: 'Next Priority Task',
          subtitle: state.nextTask != null
              ? (state.nextTask!.isInProgress
                  ? 'Task actively in progress'
                  : 'Highest priority field assignment')
              : null,
          actionLabel: 'View All Tasks',
          onActionPressed: () => context.go(AppRoutes.volunteerTasks),
        ),
        const SizedBox(height: 8),

        if (state.nextTask != null)
          _NextTaskHeroCard(
            task: state.nextTask!,
            onTap: () => context.go(
              AppRoutes.volunteerTaskDetailPath(state.nextTask!.dispatchId),
            ),
          )
        else
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(
                color: theme.colorScheme.outlineVariant.withOpacity(0.5),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: appTheme.primarySoft,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.check_circle_outline_rounded,
                      color: theme.colorScheme.primary,
                      size: 26,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'All Active Tasks Handled',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'No pending field dispatches require your immediate action.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

        const SizedBox(height: 28),

        // Recent Assignments Section
        SectionHeader(
          title: 'Recent Field Assignments',
          subtitle: 'Active dispatches and recent deliveries',
          actionLabel: state.tasks.length > 3 ? 'See All' : null,
          onActionPressed: () => context.go(AppRoutes.volunteerTasks),
        ),
        const SizedBox(height: 8),

        ...state.recentTasks.map(
          (task) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _VolunteerTaskCard(
              task: task,
              onTap: () => context.go(
                AppRoutes.volunteerTaskDetailPath(task.dispatchId),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Gradient header displaying greeting, current date, and notifications.
class _VolunteerHeader extends StatelessWidget {
  const _VolunteerHeader({
    required this.userName,
    required this.unreadCount,
    required this.isRefreshing,
    required this.onRefresh,
    required this.onNotifications,
  });

  final String userName;
  final int unreadCount;
  final bool isRefreshing;
  final VoidCallback onRefresh;
  final VoidCallback onNotifications;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;
    final formattedDate =
        DateFormat('EEEE, d MMMM yyyy').format(DateTime.now());

    return Container(
      decoration: BoxDecoration(gradient: appTheme.heroGradient),
      padding: const EdgeInsets.fromLTRB(20, 20, 12, 24),
      child: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 800),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.2),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.volunteer_activism_rounded,
                                  color: Colors.white,
                                  size: 13,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'Volunteer Portal',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 0.3,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            formattedDate,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: Colors.white.withOpacity(0.85),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Assalam-o-Alaikum,',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: Colors.white.withOpacity(0.9),
                        ),
                      ),
                      Text(
                        userName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
                Theme(
                  data: theme.copyWith(
                    iconTheme: const IconThemeData(color: Colors.white),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Refresh tasks',
                        onPressed: isRefreshing ? null : onRefresh,
                        icon: isRefreshing
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.refresh_rounded),
                      ),
                      NotificationBell(
                        unreadCount: unreadCount,
                        onPressed: onNotifications,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Three summary tiles displaying Assigned, In Progress, and Waiting Verification counts.
class _SummaryTilesRow extends StatelessWidget {
  const _SummaryTilesRow({required this.state});

  final VolunteerHomeState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 480;

        final tiles = [
          StatTile(
            title: 'Assigned',
            count: state.assignedCount,
            icon: Icons.assignment_ind_outlined,
            iconColor: appTheme.statusAssigned,
            onTap: () =>
                context.go('${AppRoutes.volunteerTasks}?status=ASSIGNED'),
          ),
          StatTile(
            title: 'In Progress',
            count: state.inProgressCount,
            icon: Icons.directions_run_rounded,
            iconColor: theme.colorScheme.primary,
            onTap: () =>
                context.go('${AppRoutes.volunteerTasks}?status=IN_PROGRESS'),
          ),
          StatTile(
            title: 'Waiting Verification',
            count: state.waitingForVerificationCount,
            icon: Icons.verified_outlined,
            iconColor: appTheme.statusDeliverySubmitted,
            onTap: () => context.go(
                '${AppRoutes.volunteerTasks}?status=DELIVERY_SUBMITTED'),
          ),
        ];

        if (isNarrow) {
          return Column(
            children: [
              tiles[0],
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(child: tiles[1]),
                  const SizedBox(width: 8),
                  Expanded(child: tiles[2]),
                ],
              ),
            ],
          );
        }

        return Row(
          children: [
            Expanded(child: tiles[0]),
            const SizedBox(width: 10),
            Expanded(child: tiles[1]),
            const SizedBox(width: 10),
            Expanded(child: tiles[2]),
          ],
        );
      },
    );
  }
}

/// Large Hero Card presenting the highest-priority "Next Task" for the volunteer.
class _NextTaskHeroCard extends StatelessWidget {
  const _NextTaskHeroCard({
    required this.task,
    required this.onTap,
  });

  final VolunteerTask task;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;
    final isUrgent = task.timeSensitivity?.toUpperCase() == 'IMMEDIATE';
    final hasReopen =
        task.reopenReason != null && task.reopenReason!.trim().isNotEmpty;
    final displayTicket = task.ticketId.isNotEmpty
        ? task.ticketId
        : (task.dispatchId.length >= 8
            ? task.dispatchId.substring(0, 8)
            : task.dispatchId);

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: hasReopen
              ? appTheme.statusObjectionRaised.withOpacity(0.6)
              : (isUrgent
                  ? appTheme.severityCritical.withOpacity(0.5)
                  : theme.colorScheme.outlineVariant.withOpacity(0.6)),
          width: hasReopen || isUrgent ? 1.5 : 1.0,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Reopened Warning Banner (if task was returned for revision)
              if (hasReopen) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: appTheme.statusObjectionRaised.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: appTheme.statusObjectionRaised.withOpacity(0.3),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.warning_amber_rounded,
                        color: appTheme.statusObjectionRaised,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Returned for Revision by Reception',
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: appTheme.statusObjectionRaised,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              task.reopenReason!,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurface,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
              ],

              // Top row: Ticket ID, StatusChip, SeverityBadge
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '#$displayTicket',
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  StatusChip(
                    status: task.dispatchStatus.toApi(),
                    applicantFacing: false,
                    compact: true,
                  ),
                  const Spacer(),
                  if (task.severityLevel != null) ...[
                    SeverityBadge(
                      severity: task.severityLevel!,
                      compact: true,
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 12),

              // Applicant Name & Location
              Text(
                task.applicantName ?? 'Applicant',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),

              // Address / Location row
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.location_on_outlined,
                    size: 16,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      task.location ?? 'No address specified',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              // Crisis Type & Details Tags
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (task.crisisType != null && task.crisisType!.isNotEmpty)
                    _TagChip(
                      label: _formatCrisisType(task.crisisType!),
                      icon: Icons.category_outlined,
                    ),
                  _TagChip(
                    label: '${task.familySize} family members',
                    icon: Icons.people_outline_rounded,
                  ),
                  if (isUrgent)
                    _TagChip(
                      label: 'Immediate Dispatch',
                      icon: Icons.bolt_rounded,
                      color: appTheme.severityCritical,
                    ),
                ],
              ),
              const SizedBox(height: 14),

              // Field Instructions Box
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color:
                      theme.colorScheme.surfaceContainerHighest.withOpacity(0.4),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: theme.colorScheme.outlineVariant.withOpacity(0.5),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.assignment_outlined,
                          size: 15,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Instructions',
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      task.volunteerInstruction ??
                          task.recommendedActionPlan ??
                          'Deliver aid according to standard protocol.',
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        height: 1.4,
                      ),
                    ),
                    if (task.recommendedResource != null &&
                        task.recommendedResource!.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Resource: ${task.recommendedResource}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontStyle: FontStyle.italic,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Action CTA Button
              if (task.canStart)
                AppButton(
                  text: 'View & Start Task',
                  icon: Icons.play_arrow_rounded,
                  variant: AppButtonVariant.gradientPrimary,
                  onPressed: onTap,
                )
              else if (task.canSubmitCompletion)
                AppButton(
                  text: 'Continue & Submit Proof',
                  icon: Icons.upload_file_rounded,
                  variant: AppButtonVariant.gradientPrimary,
                  onPressed: onTap,
                )
              else if (task.isSubmitted)
                AppButton(
                  text: 'Under Verification — View Details',
                  icon: Icons.hourglass_top_rounded,
                  variant: AppButtonVariant.tonal,
                  onPressed: onTap,
                )
              else
                AppButton(
                  text: 'View Task Details',
                  icon: Icons.arrow_forward_rounded,
                  variant: AppButtonVariant.secondary,
                  onPressed: onTap,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Compact volunteer task list item card.
class _VolunteerTaskCard extends StatelessWidget {
  const _VolunteerTaskCard({
    required this.task,
    required this.onTap,
  });

  final VolunteerTask task;
  final VoidCallback onTap;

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
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: theme.colorScheme.outlineVariant.withOpacity(0.5),
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Crisis Icon / Badge
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: appTheme.primarySoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  _getCrisisIcon(task.crisisType),
                  color: theme.colorScheme.primary,
                  size: 22,
                ),
              ),
              const SizedBox(width: 14),

              // Middle: Name, Ticket, Location
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          '#$displayTicket',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(width: 6),
                        StatusChip(
                          status: task.dispatchStatus.toApi(),
                          applicantFacing: false,
                          compact: true,
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      task.applicantName ?? 'Applicant',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (task.location != null && task.location!.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        task.location!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              const SizedBox(width: 8),
              Icon(
                Icons.chevron_right_rounded,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }

  IconData _getCrisisIcon(String? rawCrisis) {
    switch (rawCrisis?.toLowerCase().trim()) {
      case 'food':
        return Icons.restaurant_rounded;
      case 'medical':
        return Icons.local_hospital_rounded;
      case 'education':
        return Icons.school_rounded;
      case 'emergency_cash':
        return Icons.payments_rounded;
      case 'flood_relief':
        return Icons.water_damage_rounded;
      default:
        return Icons.help_outline_rounded;
    }
  }
}

/// Formats snake_case crisis type cleanly for display.
String _formatCrisisType(String raw) {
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
      return raw
          .split('_')
          .where((s) => s.isNotEmpty)
          .map((s) => '${s[0].toUpperCase()}${s.substring(1).toLowerCase()}')
          .join(' ');
  }
}

/// Small pill chip for meta information.
class _TagChip extends StatelessWidget {
  const _TagChip({
    required this.label,
    required this.icon,
    this.color,
  });

  final String label;
  final IconData icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final effectiveColor = color ?? theme.colorScheme.onSurfaceVariant;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: effectiveColor.withOpacity(0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: effectiveColor.withOpacity(0.25),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: effectiveColor),
          const SizedBox(width: 4),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: effectiveColor,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
