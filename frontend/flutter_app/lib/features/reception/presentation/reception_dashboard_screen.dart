import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:raahai/core/router/app_routes.dart';
import 'package:raahai/core/theme/app_theme_extension.dart';
import 'package:raahai/core/widgets/app_button.dart';
import 'package:raahai/core/widgets/empty_state.dart';
import 'package:raahai/core/widgets/error_state.dart';
import 'package:raahai/core/widgets/notification_bell.dart';
import 'package:raahai/core/widgets/section_header.dart';
import 'package:raahai/core/widgets/severity_badge.dart';
import 'package:raahai/core/widgets/skeleton_box.dart';
import 'package:raahai/core/widgets/stat_tile.dart';
import 'package:raahai/core/widgets/status_chip.dart';
import 'package:raahai/features/notifications/application/notifications_controller.dart';
import 'package:raahai/features/reception/application/dashboard_controller.dart';
import 'package:raahai/features/reception/data/models/dashboard_models.dart';

/// Reception & Admin live operations dashboard backed by `GET /dashboard/summary`.
class ReceptionDashboardScreen extends ConsumerWidget {
  const ReceptionDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summaryAsync = ref.watch(dashboardControllerProvider);
    final unreadCount = ref.watch(notificationsControllerProvider).unreadCount;
    final theme = Theme.of(context);

    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () =>
              ref.read(dashboardControllerProvider.notifier).refresh(),
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                sliver: SliverToBoxAdapter(
                  child: _DashboardHeader(
                    unreadCount: unreadCount,
                    isRefreshing: summaryAsync.isLoading,
                    onRefresh: () => ref
                        .read(dashboardControllerProvider.notifier)
                        .refresh(),
                    onNotifications: () =>
                        context.push(AppRoutes.notifications),
                    onWalkIn: () => context.push(AppRoutes.receptionCasesNew),
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                sliver: summaryAsync.when(
                  loading: () => const SliverToBoxAdapter(
                    child: _DashboardLoadingSkeleton(),
                  ),
                  error: (error, _) => SliverToBoxAdapter(
                    child: ErrorState(
                      message: error.toString(),
                      onRetry: () => ref
                          .read(dashboardControllerProvider.notifier)
                          .refresh(),
                    ),
                  ),
                  data: (summary) => SliverToBoxAdapter(
                    child: _DashboardBody(
                      summary: summary,
                      theme: theme,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DashboardHeader extends StatelessWidget {
  const _DashboardHeader({
    required this.unreadCount,
    required this.isRefreshing,
    required this.onRefresh,
    required this.onNotifications,
    required this.onWalkIn,
  });

  final int unreadCount;
  final bool isRefreshing;
  final VoidCallback onRefresh;
  final VoidCallback onNotifications;
  final VoidCallback onWalkIn;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isWide = MediaQuery.sizeOf(context).width >= 680;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Operations Dashboard',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Real-time case intake, AI triage & volunteer dispatch',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.textTheme.bodySmall?.color?.withOpacity(0.75),
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Refresh dashboard',
              onPressed: isRefreshing ? null : onRefresh,
              icon: isRefreshing
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh_rounded),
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
                onPressed: onWalkIn,
              ),
            ],
          ],
        ),
        if (!isWide) ...[
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: AppButton(
              label: 'Enter Walk-In / Phone Case',
              icon: Icons.add_rounded,
              onPressed: onWalkIn,
            ),
          ),
        ],
      ],
    );
  }
}

class _DashboardBody extends StatelessWidget {
  const _DashboardBody({
    required this.summary,
    required this.theme,
  });

  final DashboardSummary summary;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    final appTheme = context.appTheme;
    final byStatus = summary.byStatus;
    final needsReviewCount = (byStatus['READY_FOR_REVIEW'] ?? 0) +
        (byStatus['PENDING_REVIEW'] ?? 0);
    final activeDispatchCount = (byStatus['ASSIGNED'] ?? 0) +
        (byStatus['IN_PROGRESS'] ?? 0) +
        (byStatus['DELIVERY_SUBMITTED'] ?? 0);
    final completedCount = byStatus['COMPLETED'] ?? 0;

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final kpiColumns = width >= 960
            ? 4
            : width >= 560
                ? 2
                : (width < 340 ? 1 : 2);
        final twoCol = width >= 840;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. Top KPI Grid
            GridView.count(
              crossAxisCount: kpiColumns,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: width >= 960 ? 1.55 : (width < 380 ? 1.25 : 1.38),
              children: [
                StatTile(
                  title: 'Total Cases',
                  count: summary.totalApplications,
                  icon: Icons.folder_copy_outlined,
                  iconColor: theme.colorScheme.primary,
                  onTap: () => context.go(AppRoutes.receptionCases),
                ),
                StatTile(
                  title: 'Needs Review',
                  count: needsReviewCount,
                  icon: Icons.fact_check_outlined,
                  iconColor: appTheme.statusPendingReview,
                  onTap: () => context.go(AppRoutes.receptionCases),
                ),
                StatTile(
                  title: 'Active Dispatch',
                  count: activeDispatchCount,
                  icon: Icons.local_shipping_outlined,
                  iconColor: appTheme.statusAssigned,
                  onTap: () => context.go(AppRoutes.receptionCases),
                ),
                StatTile(
                  title: 'Completed',
                  count: completedCount,
                  icon: Icons.verified_outlined,
                  iconColor: appTheme.statusCompleted,
                  onTap: () => context.go(AppRoutes.receptionCases),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // 2. Severity Breakdown Card
            _SeverityBreakdownCard(breakdown: summary.severityBreakdown),
            const SizedBox(height: 16),

            // 3. Volunteer Capacity + Intake & Crisis Breakdown
            if (twoCol)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _VolunteerCapacityCard(
                      metrics: summary.volunteerMetrics,
                      onManage: () =>
                          context.go(AppRoutes.receptionVolunteers),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: _SourceAndCrisisCard(
                      bySource: summary.bySource,
                      crisisBreakdown: summary.crisisBreakdown,
                    ),
                  ),
                ],
              )
            else ...[
              _VolunteerCapacityCard(
                metrics: summary.volunteerMetrics,
                onManage: () => context.go(AppRoutes.receptionVolunteers),
              ),
              const SizedBox(height: 16),
              _SourceAndCrisisCard(
                bySource: summary.bySource,
                crisisBreakdown: summary.crisisBreakdown,
              ),
            ],
            const SizedBox(height: 20),

            // 4. Recent High & Critical Cases
            SectionHeader(
              title: 'Critical & High Priority Cases',
              subtitle: 'Top urgent cases flagged by AI severity scoring',
              actionLabel: 'Open Queue',
              onActionPressed: () => context.go(AppRoutes.receptionCases),
            ),
            const SizedBox(height: 4),
            if (summary.recentCriticalCases.isEmpty)
              const EmptyState(
                icon: Icons.shield_outlined,
                title: 'No critical cases right now',
                message:
                    'High and critical severity cases will appear here as soon as triage completes.',
              )
            else
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: summary.recentCriticalCases.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final item = summary.recentCriticalCases[index];
                  return _CriticalCaseTile(
                    item: item,
                    onTap: () => context.push(
                      AppRoutes.receptionCaseDetailPath(item.applicationId),
                    ),
                  );
                },
              ),
          ],
        );
      },
    );
  }
}

class _SeverityBreakdownCard extends StatelessWidget {
  const _SeverityBreakdownCard({required this.breakdown});

  final SeverityBreakdown breakdown;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;
    final total = breakdown.critical +
        breakdown.high +
        breakdown.medium +
        breakdown.low;

    final entries = [
      ('CRITICAL', breakdown.critical, appTheme.severityCritical),
      ('HIGH', breakdown.high, appTheme.severityHigh),
      ('MEDIUM', breakdown.medium, appTheme.severityMedium),
      ('LOW', breakdown.low, appTheme.severityLow),
    ];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'Severity Distribution',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                Text(
                  '$total assessed',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.textTheme.bodySmall?.color?.withOpacity(0.7),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                height: 10,
                child: total == 0
                    ? Container(color: theme.colorScheme.surfaceContainerHighest)
                    : Row(
                        children: entries
                            .where((e) => e.$2 > 0)
                            .map(
                              (e) => Expanded(
                                flex: e.$2,
                                child: Container(color: e.$3),
                              ),
                            )
                            .toList(growable: false),
                      ),
              ),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: entries
                  .map(
                    (e) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: e.$3.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: e.$3.withOpacity(0.28)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SeverityBadge(severity: e.$1, compact: true),
                          const SizedBox(width: 8),
                          Text(
                            '${e.$2}',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                  .toList(growable: false),
            ),
          ],
        ),
      ),
    );
  }
}

class _VolunteerCapacityCard extends StatelessWidget {
  const _VolunteerCapacityCard({
    required this.metrics,
    required this.onManage,
  });

  final VolunteerMetrics metrics;
  final VoidCallback onManage;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'Volunteer Capacity',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                TextButton(
                  onPressed: onManage,
                  child: const Text('Manage'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                _MetricPill(
                  label: 'Total',
                  value: metrics.total,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 10),
                _MetricPill(
                  label: 'Available',
                  value: metrics.available,
                  color: appTheme.statusCompleted,
                ),
                const SizedBox(width: 10),
                _MetricPill(
                  label: 'Busy',
                  value: metrics.busy,
                  color: appTheme.statusObjectionRaised,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MetricPill extends StatelessWidget {
  const _MetricPill({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final int value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: color.withOpacity(0.08),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withOpacity(0.25)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$value',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SourceAndCrisisCard extends StatelessWidget {
  const _SourceAndCrisisCard({
    required this.bySource,
    required this.crisisBreakdown,
  });

  final Map<String, int> bySource;
  final Map<String, int> crisisBreakdown;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final userApp = bySource['USER_APP'] ?? 0;
    final reception = bySource['RECEPTION'] ?? 0;
    final crisisTotal =
        crisisBreakdown.values.fold<int>(0, (sum, v) => sum + v);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Intake Channels & Crisis Mix',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                Chip(
                  avatar: const Icon(Icons.smartphone_rounded, size: 16),
                  label: Text('Applicant App: $userApp'),
                ),
                Chip(
                  avatar: const Icon(Icons.support_agent_rounded, size: 16),
                  label: Text('Reception Desk: $reception'),
                ),
              ],
            ),
            if (crisisBreakdown.isNotEmpty) ...[
              const SizedBox(height: 12),
              ...crisisBreakdown.entries.map((entry) {
                final fraction =
                    crisisTotal == 0 ? 0.0 : entry.value / crisisTotal;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            _formatCrisisLabel(entry.key),
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            '${entry.value}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: fraction,
                          minHeight: 6,
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ],
          ],
        ),
      ),
    );
  }

  String _formatCrisisLabel(String raw) {
    return raw
        .split('_')
        .where((s) => s.isNotEmpty)
        .map((s) => s[0].toUpperCase() + s.substring(1))
        .join(' ');
  }
}

class _CriticalCaseTile extends StatelessWidget {
  const _CriticalCaseTile({
    required this.item,
    required this.onTap,
  });

  final CriticalCaseItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    item.ticketId,
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (item.severityLevel != null)
                    SeverityBadge(
                      severity: item.severityLevel!,
                      compact: true,
                    ),
                  const Spacer(),
                  StatusChip(
                    status: item.workflowStatus,
                    applicantFacing: false,
                    compact: true,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                item.applicantName?.isNotEmpty == true
                    ? item.applicantName!
                    : 'Unnamed Applicant',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 12,
                runSpacing: 4,
                children: [
                  if (item.location != null && item.location!.isNotEmpty)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.location_on_outlined, size: 14),
                        const SizedBox(width: 3),
                        Text(
                          item.location!,
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  if (item.crisisType != null && item.crisisType!.isNotEmpty)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.category_outlined, size: 14),
                        const SizedBox(width: 3),
                        Text(
                          item.crisisType!,
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  if (item.severityScore != null)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.speed_rounded, size: 14),
                        const SizedBox(width: 3),
                        Text(
                          'Score ${item.severityScore!.toStringAsFixed(1)}',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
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

class _DashboardLoadingSkeleton extends StatelessWidget {
  const _DashboardLoadingSkeleton();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 1.4,
          children: const [
            SkeletonBox(height: 96, borderRadius: 20),
            SkeletonBox(height: 96, borderRadius: 20),
            SkeletonBox(height: 96, borderRadius: 20),
            SkeletonBox(height: 96, borderRadius: 20),
          ],
        ),
        const SizedBox(height: 16),
        const SkeletonBox(height: 120, width: double.infinity, borderRadius: 20),
        const SizedBox(height: 16),
        const SkeletonBox(height: 110, width: double.infinity, borderRadius: 20),
        const SizedBox(height: 16),
        const SkeletonBox(height: 90, width: double.infinity, borderRadius: 20),
      ],
    );
  }
}
