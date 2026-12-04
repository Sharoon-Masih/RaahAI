import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_theme_extension.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_dropdown.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/error_state.dart';
import '../../../core/widgets/filter_chips_bar.dart';
import '../../../core/widgets/notification_bell.dart';
import '../../../core/widgets/phone_link.dart';
import '../../../core/widgets/search_bar_field.dart';
import '../../../core/widgets/severity_badge.dart';
import '../../../core/widgets/staggered_entry.dart';
import '../../../core/widgets/skeleton_box.dart';
import '../../../core/widgets/status_chip.dart';
import '../../applicant/data/models/application_enums.dart';
import '../../applicant/data/models/application_models.dart';
import '../../notifications/application/notifications_controller.dart';
import '../application/reception_queue_controller.dart';

/// Filter option for status chips in the Reception Queue.
class _StatusFilterOption {
  const _StatusFilterOption(this.label, this.status);

  final String label;
  final WorkflowStatus? status;
}

const _statusOptions = [
  _StatusFilterOption('All', null),
  _StatusFilterOption('Needs Review', WorkflowStatus.pendingReview),
  _StatusFilterOption('AI Processing', WorkflowStatus.aiProcessing),
  _StatusFilterOption('Objections', WorkflowStatus.objectionRaised),
  _StatusFilterOption('Approved', WorkflowStatus.approved),
  _StatusFilterOption('Assigned', WorkflowStatus.assigned),
  _StatusFilterOption('In Progress', WorkflowStatus.inProgress),
  _StatusFilterOption('Delivery Submitted', WorkflowStatus.deliverySubmitted),
  _StatusFilterOption('Completed', WorkflowStatus.completed),
  _StatusFilterOption('Rejected', WorkflowStatus.rejected),
];

/// Reception & Admin case triage queue screen at `/reception/cases`.
class ReceptionCaseQueueScreen extends ConsumerStatefulWidget {
  const ReceptionCaseQueueScreen({super.key});

  @override
  ConsumerState<ReceptionCaseQueueScreen> createState() =>
      _ReceptionCaseQueueScreenState();
}

class _ReceptionCaseQueueScreenState
    extends ConsumerState<ReceptionCaseQueueScreen> {
  final _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final maxScroll = _scrollController.position.maxScrollExtent;
    final current = _scrollController.position.pixels;
    if (current >= maxScroll - 200) {
      ref.read(receptionQueueControllerProvider.notifier).loadMore();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(receptionQueueControllerProvider);
    final unreadCount =
        ref.watch(notificationsControllerProvider).unreadCount;
    final theme = Theme.of(context);
    final isWide = MediaQuery.sizeOf(context).width >= 768;

    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => ref
              .read(receptionQueueControllerProvider.notifier)
              .refresh(showLoading: false),
          child: CustomScrollView(
            controller: _scrollController,
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              // Header
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                sliver: SliverToBoxAdapter(
                  child: _QueueHeader(
                    unreadCount: unreadCount,
                    isWide: isWide,
                    onNotifications: () =>
                        context.push(AppRoutes.notifications),
                    onNewWalkIn: () =>
                        context.push(AppRoutes.receptionCasesNew),
                  ),
                ),
              ),

              // Filter Controls
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                sliver: SliverToBoxAdapter(
                  child: _QueueFilterSection(
                    state: state,
                    isWide: isWide,
                    controller:
                        ref.read(receptionQueueControllerProvider.notifier),
                  ),
                ),
              ),

              // Results Count Bar
              if (state.pagination != null && !state.isLoading)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                  sliver: SliverToBoxAdapter(
                    child: Row(
                      children: [
                        Text(
                          'Showing ${state.items.length} of ${state.pagination!.totalRecords} cases',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: theme.textTheme.bodySmall?.color
                                ?.withOpacity(0.7),
                          ),
                        ),
                        const Spacer(),
                        if (state.hasActiveFilter)
                          TextButton(
                            onPressed: () => ref
                                .read(receptionQueueControllerProvider.notifier)
                                .clearFilters(),
                            style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                            ),
                            child: const Text('Reset filters'),
                          ),
                      ],
                    ),
                  ),
                ),

              // Main Body: Loading, Error, Empty, or List
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
                sliver: _buildSliverBody(context, state),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSliverBody(BuildContext context, ReceptionQueueState state) {
    if (state.isLoading) {
      return const SliverToBoxAdapter(
        child: _QueueLoadingSkeleton(),
      );
    }

    if (state.error != null && state.items.isEmpty) {
      return SliverToBoxAdapter(
        child: ErrorState(
          message: state.error!.message,
          onRetry: () =>
              ref.read(receptionQueueControllerProvider.notifier).refresh(),
        ),
      );
    }

    if (state.items.isEmpty) {
      return SliverToBoxAdapter(
        child: EmptyState(
          icon: Icons.inbox_outlined,
          title: state.hasActiveFilter
              ? 'No cases match your filters'
              : 'No cases in queue',
          message: state.hasActiveFilter
              ? 'Try widening your search keywords or resetting filters.'
              : 'Incoming applications submitted via mobile app or walk-in will appear here.',
          actionLabel:
              state.hasActiveFilter ? 'Reset filters' : 'Enter Walk-In Case',
          onActionPressed: state.hasActiveFilter
              ? () => ref
                  .read(receptionQueueControllerProvider.notifier)
                  .clearFilters()
              : () => context.push(AppRoutes.receptionCasesNew),
        ),
      );
    }

    return SliverList(
      delegate: SliverChildBuilderDelegate(
        (context, index) {
          if (index >= state.items.length) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(child: CircularProgressIndicator()),
            );
          }

          final item = state.items[index];
          return StaggeredEntryItem(
            index: index,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _ReceptionCaseItemCard(
                item: item,
                onTap: () =>
                    context.push(AppRoutes.receptionCaseDetailPath(item.id)),
              ),
            ),
          );
        },
        childCount: state.items.length + (state.isLoadingMore ? 1 : 0),
      ),
    );
  }
}

class _QueueHeader extends StatelessWidget {
  const _QueueHeader({
    required this.unreadCount,
    required this.isWide,
    required this.onNotifications,
    required this.onNewWalkIn,
  });

  final int unreadCount;
  final bool isWide;
  final VoidCallback onNotifications;
  final VoidCallback onNewWalkIn;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Case Intake Queue',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Triage, review and dispatch humanitarian aid cases',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.textTheme.bodySmall?.color?.withOpacity(0.75),
                ),
              ),
            ],
          ),
        ),
        NotificationBell(
          unreadCount: unreadCount,
          onPressed: onNotifications,
        ),
        if (isWide) ...[
          const SizedBox(width: 8),
          AppButton(
            label: 'New Walk-In',
            icon: Icons.add_rounded,
            fullWidth: false,
            onPressed: onNewWalkIn,
          ),
        ],
      ],
    );
  }
}

class _QueueFilterSection extends StatelessWidget {
  const _QueueFilterSection({
    required this.state,
    required this.isWide,
    required this.controller,
  });

  final ReceptionQueueState state;
  final bool isWide;
  final ReceptionQueueController controller;

  @override
  Widget build(BuildContext context) {
    final selectedStatusOption = _statusOptions.firstWhere(
      (opt) => opt.status == state.workflowStatus,
      orElse: () => _statusOptions.first,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Search Field
        SearchBarField(
          hintText: 'Search by Ticket ID, applicant name, phone...',
          initialValue: state.search,
          onChanged: controller.setSearch,
        ),
        const SizedBox(height: 10),

        // 2. Status Chips Bar
        FilterChipsBar<_StatusFilterOption>(
          options: _statusOptions,
          selectedOption: selectedStatusOption,
          labelBuilder: (opt) => opt.label,
          onSelected: (opt) => controller.setWorkflowStatus(opt.status),
        ),
        const SizedBox(height: 10),

        // 3. Secondary Filter Dropdowns
        if (isWide)
          Row(
            children: [
              Expanded(
                child: _buildSeverityDropdown(),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildCrisisDropdown(),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildSourceDropdown(),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildSortDropdown(),
              ),
            ],
          )
        else
          Column(
            children: [
              Row(
                children: [
                  Expanded(child: _buildSeverityDropdown()),
                  const SizedBox(width: 8),
                  Expanded(child: _buildCrisisDropdown()),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(child: _buildSourceDropdown()),
                  const SizedBox(width: 8),
                  Expanded(child: _buildSortDropdown()),
                ],
              ),
            ],
          ),
      ],
    );
  }

  Widget _buildSeverityDropdown() {
    return AppDropdown<String?>(
      value: state.severityLevel,
      labelText: 'Severity',
      prefixIcon: const Icon(Icons.speed_rounded, size: 18),
      items: const [
        DropdownMenuItem(value: null, child: Text('All Severities')),
        DropdownMenuItem(value: 'CRITICAL', child: Text('Critical')),
        DropdownMenuItem(value: 'HIGH', child: Text('High')),
        DropdownMenuItem(value: 'MEDIUM', child: Text('Medium')),
        DropdownMenuItem(value: 'LOW', child: Text('Low')),
      ],
      onChanged: controller.setSeverityLevel,
    );
  }

  Widget _buildCrisisDropdown() {
    return AppDropdown<CrisisType?>(
      value: state.crisisType,
      labelText: 'Crisis',
      prefixIcon: const Icon(Icons.category_outlined, size: 18),
      items: [
        const DropdownMenuItem(value: null, child: Text('All Crises')),
        ...CrisisType.values.map(
          (c) => DropdownMenuItem(
            value: c,
            child: Text(c.displayLabel),
          ),
        ),
      ],
      onChanged: controller.setCrisisType,
    );
  }

  Widget _buildSourceDropdown() {
    return AppDropdown<SubmissionSource?>(
      value: state.submissionSource,
      labelText: 'Source',
      prefixIcon: const Icon(Icons.input_rounded, size: 18),
      items: const [
        DropdownMenuItem(value: null, child: Text('All Sources')),
        DropdownMenuItem(
          value: SubmissionSource.userApp,
          child: Text('Applicant App'),
        ),
        DropdownMenuItem(
          value: SubmissionSource.reception,
          child: Text('Reception Desk'),
        ),
      ],
      onChanged: controller.setSubmissionSource,
    );
  }

  Widget _buildSortDropdown() {
    return AppDropdown<String>(
      value: state.sortBy,
      labelText: 'Sort By',
      prefixIcon: const Icon(Icons.sort_rounded, size: 18),
      items: const [
        DropdownMenuItem(value: 'latest', child: Text('Latest')),
        DropdownMenuItem(value: 'severity', child: Text('Highest Severity')),
        DropdownMenuItem(value: 'urgency', child: Text('Most Urgent')),
      ],
      onChanged: (v) {
        if (v != null) controller.setSortBy(v);
      },
    );
  }
}

class _ReceptionCaseItemCard extends StatelessWidget {
  const _ReceptionCaseItemCard({
    required this.item,
    required this.onTap,
  });

  final Application item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;
    final dateFormatted =
        DateFormat('dd MMM yyyy, HH:mm').format(item.createdAt.toLocal());

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: appTheme.borderColor, width: 1),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top Row: Ticket ID + Source badge + StatusChip + Severity
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Hero(
                    tag: 'case-ticket-${item.ticketId}',
                    child: Material(
                      type: MaterialType.transparency,
                      child: Text(
                        item.ticketId,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: theme.colorScheme.primary,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _SourceBadge(source: item.submissionSource),
                  const Spacer(),
                  if (item.severityLevel != null) ...[
                    SeverityBadge(
                      severity: item.severityLevel!,
                      compact: true,
                    ),
                    const SizedBox(width: 6),
                  ],
                  StatusChip(
                    status: item.workflowStatus.toApi(),
                    applicantFacing: false,
                    compact: true,
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Applicant Info Row: Name + Phone link
              Row(
                children: [
                  Expanded(
                    child: Text(
                      item.applicantName?.isNotEmpty == true
                          ? item.applicantName!
                          : 'Unnamed Applicant',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (item.phone != null && item.phone!.isNotEmpty)
                    PhoneLink(
                      phoneNumber: item.phone!,
                      showWhatsApp: true,
                    ),
                ],
              ),

              // Normalized Location
              if (item.locationNormalized != null &&
                  item.locationNormalized!.trim().isNotEmpty) ...[
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(
                      Icons.location_on_outlined,
                      size: 14,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        item.locationNormalized!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.textTheme.bodySmall?.color
                              ?.withOpacity(0.85),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 10),

              // Crisis + Family Size + Income Badges
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (item.crisisType != null)
                    _InfoBadge(
                      icon: Icons.category_outlined,
                      label: item.crisisType!.displayLabel,
                    ),
                  _InfoBadge(
                    icon: Icons.group_outlined,
                    label: 'Family: ${item.familySize}',
                  ),
                  if (item.incomeMonthly > 0)
                    _InfoBadge(
                      icon: Icons.payments_outlined,
                      label: 'PKR ${item.incomeMonthly}/mo',
                    )
                  else
                    const _InfoBadge(
                      icon: Icons.warning_amber_rounded,
                      label: 'No monthly income',
                    ),
                  if (item.assignedVolunteerName != null &&
                      item.assignedVolunteerName!.trim().isNotEmpty)
                    _InfoBadge(
                      icon: Icons.person_pin_rounded,
                      label: 'Volunteer: ${item.assignedVolunteerName}',
                      isHighlighted: true,
                    ),
                ],
              ),
              const SizedBox(height: 12),

              // Bottom Row: Date submitted + arrow
              Row(
                children: [
                  Icon(
                    Icons.schedule_rounded,
                    size: 13,
                    color:
                        theme.textTheme.bodySmall?.color?.withOpacity(0.6),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    dateFormatted,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color:
                          theme.textTheme.bodySmall?.color?.withOpacity(0.6),
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const Spacer(),
                  Text(
                    'Review case',
                    style: TextStyle(
                      color: theme.colorScheme.primary,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 2),
                  Icon(
                    Icons.arrow_forward_ios_rounded,
                    size: 12,
                    color: theme.colorScheme.primary,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SourceBadge extends StatelessWidget {
  const _SourceBadge({required this.source});

  final SubmissionSource source;

  @override
  Widget build(BuildContext context) {
    final isReception = source == SubmissionSource.reception;
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: isReception
            ? Colors.deepPurple.withOpacity(0.12)
            : theme.colorScheme.primary.withOpacity(0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isReception
                ? Icons.support_agent_rounded
                : Icons.smartphone_rounded,
            size: 12,
            color: isReception ? Colors.deepPurple : theme.colorScheme.primary,
          ),
          const SizedBox(width: 3),
          Text(
            isReception ? 'Desk' : 'App',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color:
                  isReception ? Colors.deepPurple : theme.colorScheme.primary,
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoBadge extends StatelessWidget {
  const _InfoBadge({
    required this.icon,
    required this.label,
    this.isHighlighted = false,
  });

  final IconData icon;
  final String label;
  final bool isHighlighted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = isHighlighted
        ? theme.colorScheme.primary
        : theme.textTheme.bodySmall?.color?.withOpacity(0.75);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: isHighlighted
            ? theme.colorScheme.primary.withOpacity(0.08)
            : theme.colorScheme.surfaceContainerHighest.withOpacity(0.5),
        borderRadius: BorderRadius.circular(10),
        border: isHighlighted
            ? Border.all(color: theme.colorScheme.primary.withOpacity(0.3))
            : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: isHighlighted ? FontWeight.w700 : FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _QueueLoadingSkeleton extends StatelessWidget {
  const _QueueLoadingSkeleton();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: List.generate(
        5,
        (i) => const Padding(
          padding: EdgeInsets.only(bottom: 12),
          child: SkeletonBox(
            height: 140,
            width: double.infinity,
            borderRadius: 20,
          ),
        ),
      ),
    );
  }
}
