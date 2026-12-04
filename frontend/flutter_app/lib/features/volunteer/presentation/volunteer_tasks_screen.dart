import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_theme_extension.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/error_state.dart';
import '../../../core/widgets/notification_bell.dart';
import '../../../core/widgets/severity_badge.dart';
import '../../../core/widgets/skeleton_box.dart';
import '../../../core/widgets/staggered_entry.dart';
import '../../../core/widgets/status_chip.dart';
import '../../notifications/application/notifications_controller.dart';
import '../application/volunteer_tasks_controller.dart';
import '../data/models/volunteer_task_models.dart';

/// Volunteer Task List screen (`/volunteer/tasks`) with status tabs
/// (Assigned, In progress, Submitted, All), infinite scroll, pull-to-refresh,
/// and 4 screen states (loading, empty, error, success).
class VolunteerTasksScreen extends ConsumerStatefulWidget {
  const VolunteerTasksScreen({
    super.key,
    this.initialStatus,
  });

  final String? initialStatus;

  @override
  ConsumerState<VolunteerTasksScreen> createState() =>
      _VolunteerTasksScreenState();
}

class _VolunteerTasksScreenState extends ConsumerState<VolunteerTasksScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    final initialTab = widget.initialStatus != null
        ? VolunteerTaskTab.fromQueryParam(widget.initialStatus)
        : ref.read(volunteerTasksControllerProvider).activeTab;

    _tabController = TabController(
      length: VolunteerTaskTab.values.length,
      vsync: this,
      initialIndex: initialTab.index,
    );
    _tabController.addListener(_onTabChanged);
    _scrollController.addListener(_onScroll);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final notifier = ref.read(volunteerTasksControllerProvider.notifier);
      final currentState = ref.read(volunteerTasksControllerProvider);
      if (widget.initialStatus != null) {
        final target = VolunteerTaskTab.fromQueryParam(widget.initialStatus);
        if (currentState.activeTab != target || currentState.items.isEmpty) {
          notifier.setTab(target);
          return;
        }
      }
      if (currentState.items.isEmpty && !currentState.isLoading) {
        notifier.refresh();
      }
    });
  }

  @override
  void didUpdateWidget(covariant VolunteerTasksScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialStatus != oldWidget.initialStatus &&
        widget.initialStatus != null) {
      final target = VolunteerTaskTab.fromQueryParam(widget.initialStatus);
      if (_tabController.index != target.index) {
        _tabController.animateTo(target.index);
      }
      ref.read(volunteerTasksControllerProvider.notifier).setTab(target);
    }
  }

  @override
  void dispose() {
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onTabChanged() {
    if (_tabController.indexIsChanging) return;
    final tab = VolunteerTaskTab.values[_tabController.index];
    final currentTab = ref.read(volunteerTasksControllerProvider).activeTab;
    if (tab != currentTab) {
      ref.read(volunteerTasksControllerProvider.notifier).setTab(tab);
    }
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final maxScroll = _scrollController.position.maxScrollExtent;
    final current = _scrollController.position.pixels;
    if (current >= maxScroll - 200) {
      ref.read(volunteerTasksControllerProvider.notifier).loadMore();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final state = ref.watch(volunteerTasksControllerProvider);
    final unreadCount = ref.watch(unreadNotificationsCountProvider);

    // Keep TabController synced if controller tab changes programmatically.
    if (_tabController.index != state.activeTab.index) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _tabController.index != state.activeTab.index) {
          _tabController.animateTo(state.activeTab.index);
        }
      });
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('My Tasks'),
        actions: [
          IconButton(
            tooltip: 'Refresh tasks',
            onPressed: state.isLoading
                ? null
                : () => ref
                    .read(volunteerTasksControllerProvider.notifier)
                    .refresh(showLoading: false),
            icon: state.isLoading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh_rounded),
          ),
          NotificationBell(
            unreadCount: unreadCount,
            onPressed: () => context.go(AppRoutes.notifications),
          ),
          const SizedBox(width: 4),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: Align(
            alignment: Alignment.centerLeft,
            child: TabBar(
              controller: _tabController,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              indicatorColor: theme.colorScheme.primary,
              labelColor: theme.colorScheme.primary,
              unselectedLabelColor: theme.colorScheme.onSurfaceVariant,
              tabs: VolunteerTaskTab.values
                  .map((t) => Tab(text: t.label))
                  .toList(),
            ),
          ),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 800),
            child: _buildBody(context, theme, state),
          ),
        ),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    ThemeData theme,
    VolunteerTasksState state,
  ) {
    // 1. Loading State
    if (state.isLoading && state.items.isEmpty) {
      return const SkeletonList(itemCount: 5);
    }

    // 2. Error State
    if (state.error != null && state.items.isEmpty) {
      return ErrorState(
        message: state.error!.message,
        onRetry: () =>
            ref.read(volunteerTasksControllerProvider.notifier).refresh(),
      );
    }

    // 3. Empty State (pull-to-refresh enabled)
    if (state.items.isEmpty) {
      final isFiltered = state.activeTab != VolunteerTaskTab.all;
      return RefreshIndicator(
        onRefresh: () => ref
            .read(volunteerTasksControllerProvider.notifier)
            .refresh(showLoading: false),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            const SizedBox(height: 48),
            EmptyState(
              icon: _emptyIconForTab(state.activeTab),
              title: _emptyTitleForTab(state.activeTab),
              message: _emptyMessageForTab(state.activeTab),
              actionLabel: isFiltered ? 'View All Tasks' : 'Refresh',
              onActionPressed: () {
                if (isFiltered) {
                  _tabController.animateTo(VolunteerTaskTab.all.index);
                  ref
                      .read(volunteerTasksControllerProvider.notifier)
                      .setTab(VolunteerTaskTab.all);
                } else {
                  ref
                      .read(volunteerTasksControllerProvider.notifier)
                      .refresh();
                }
              },
            ),
          ],
        ),
      );
    }

    // 4. Success State with pagination & pull-to-refresh
    return RefreshIndicator(
      onRefresh: () => ref
          .read(volunteerTasksControllerProvider.notifier)
          .refresh(showLoading: false),
      child: ListView.separated(
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        itemCount: state.items.length + (state.hasMore || state.isLoadingMore ? 1 : 0),
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          if (index >= state.items.length) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: state.isLoadingMore
                    ? const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(strokeWidth: 2.5),
                      )
                    : TextButton.icon(
                        onPressed: () => ref
                            .read(volunteerTasksControllerProvider.notifier)
                            .loadMore(),
                        icon: const Icon(Icons.expand_more_rounded),
                        label: const Text('Load more tasks'),
                      ),
              ),
            );
          }

          final task = state.items[index];
          return StaggeredEntryItem(
            index: index,
            child: _TaskListCard(
              task: task,
              onTap: () => context.go(
                AppRoutes.volunteerTaskDetailPath(task.dispatchId),
              ),
            ),
          );
        },
      ),
    );
  }

  IconData _emptyIconForTab(VolunteerTaskTab tab) {
    switch (tab) {
      case VolunteerTaskTab.assigned:
        return Icons.assignment_ind_outlined;
      case VolunteerTaskTab.inProgress:
        return Icons.directions_run_rounded;
      case VolunteerTaskTab.submitted:
        return Icons.verified_outlined;
      case VolunteerTaskTab.all:
        return Icons.inbox_rounded;
    }
  }

  String _emptyTitleForTab(VolunteerTaskTab tab) {
    switch (tab) {
      case VolunteerTaskTab.assigned:
        return 'No assigned tasks';
      case VolunteerTaskTab.inProgress:
        return 'No tasks in progress';
      case VolunteerTaskTab.submitted:
        return 'No submitted deliveries';
      case VolunteerTaskTab.all:
        return 'No tasks found';
    }
  }

  String _emptyMessageForTab(VolunteerTaskTab tab) {
    switch (tab) {
      case VolunteerTaskTab.assigned:
        return 'New field dispatches assigned to you will appear here.';
      case VolunteerTaskTab.inProgress:
        return 'Start an assigned task from the Assigned tab to track active field work.';
      case VolunteerTaskTab.submitted:
        return 'Completed deliveries awaiting Reception verification will appear here.';
      case VolunteerTaskTab.all:
        return 'You currently have no task assignments on record.';
    }
  }
}

/// Volunteer task list card showing crisis icon, area, applicant first name,
/// status chip, and assigned time.
class _TaskListCard extends StatelessWidget {
  const _TaskListCard({
    required this.task,
    required this.onTap,
  });

  final VolunteerTask task;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;
    final firstName = _extractFirstName(task.applicantName);
    final assignedTime = _formatAssignedTime(task.assignedAt);
    final hasReopen =
        task.reopenReason != null && task.reopenReason!.trim().isNotEmpty;

    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: hasReopen
              ? appTheme.statusObjectionRaised.withOpacity(0.5)
              : theme.colorScheme.outlineVariant.withOpacity(0.55),
          width: hasReopen ? 1.5 : 1.0,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Crisis Icon Container
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: appTheme.primarySoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      _crisisIcon(task.crisisType),
                      color: theme.colorScheme.primary,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),

                  // Applicant First Name, Area, Ticket ID
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                firstName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            if (task.severityLevel != null)
                              SeverityBadge(
                                severity: task.severityLevel!,
                                compact: true,
                              ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Icon(
                              Icons.location_on_outlined,
                              size: 15,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                task.location?.trim().isNotEmpty == true
                                    ? task.location!
                                    : 'Area not specified',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Bottom row: StatusChip + Assigned time
              Row(
                children: [
                  StatusChip(
                    status: task.dispatchStatus.toApi(),
                    applicantFacing: false,
                    compact: true,
                  ),
                  if (hasReopen) ...[
                    const SizedBox(width: 6),
                    Icon(
                      Icons.warning_amber_rounded,
                      size: 16,
                      color: appTheme.statusObjectionRaised,
                    ),
                  ],
                  const Spacer(),
                  Icon(
                    Icons.schedule_rounded,
                    size: 14,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    assignedTime,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _extractFirstName(String? fullName) {
    final trimmed = fullName?.trim() ?? '';
    if (trimmed.isEmpty) return 'Applicant';
    final parts = trimmed.split(RegExp(r'\s+'));
    return parts.first;
  }

  static String _formatAssignedTime(DateTime dateTime) {
    final local = dateTime.toLocal();
    final now = DateTime.now();
    final isToday = local.year == now.year &&
        local.month == now.month &&
        local.day == now.day;
    if (isToday) {
      return 'Today, ${DateFormat.jm().format(local)}';
    }
    return DateFormat('d MMM, h:mm a').format(local);
  }

  static IconData _crisisIcon(String? rawCrisis) {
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
        return Icons.volunteer_activism_outlined;
    }
  }
}
