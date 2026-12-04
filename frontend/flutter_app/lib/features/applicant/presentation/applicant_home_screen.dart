import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_theme_extension.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/case_card.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/error_state.dart';
import '../../../core/widgets/notification_bell.dart';
import '../../../core/widgets/section_header.dart';
import '../../../core/widgets/skeleton_box.dart';
import '../../../core/widgets/stat_tile.dart';
import '../../../core/widgets/status_chip.dart';
import '../../auth/application/session_controller.dart';
import '../../notifications/application/notifications_controller.dart';
import '../application/applicant_home_controller.dart';
import '../data/models/application_models.dart';

/// Applicant Home screen (`/applicant/home`, mobile-first 360px).
class ApplicantHomeScreen extends ConsumerStatefulWidget {
  const ApplicantHomeScreen({super.key});

  @override
  ConsumerState<ApplicantHomeScreen> createState() =>
      _ApplicantHomeScreenState();
}

class _ApplicantHomeScreenState extends ConsumerState<ApplicantHomeScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final state = ref.read(applicantHomeControllerProvider);
      if (state.cases.isEmpty && !state.isLoading) {
        ref.read(applicantHomeControllerProvider.notifier).load();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;
    final userName =
        ref.watch(sessionControllerProvider.select((s) => s.user?.fullName)) ??
            'Applicant';
    final unreadCount = ref.watch(unreadNotificationsCountProvider);
    final state = ref.watch(applicantHomeControllerProvider);

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () => ref
            .read(applicantHomeControllerProvider.notifier)
            .load(showLoading: false),
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            // Gradient Greeting Header
            SliverToBoxAdapter(
              child: Container(
                decoration: BoxDecoration(gradient: appTheme.heroGradient),
                padding: const EdgeInsets.fromLTRB(20, 20, 12, 24),
                child: SafeArea(
                  bottom: false,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 720),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Assalam-o-Alaikum,',
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: Colors.white.withOpacity(0.85),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  userName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style:
                                      theme.textTheme.headlineSmall?.copyWith(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Theme(
                            data: theme.copyWith(
                              iconTheme: const IconThemeData(
                                color: Colors.white,
                              ),
                            ),
                            child: NotificationBell(
                              unreadCount: unreadCount,
                              onPressed: () =>
                                  context.go(AppRoutes.notifications),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // Body Content
            SliverToBoxAdapter(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Primary CTA Card: "Need help? Apply now"
                        _ApplyNowCard(
                          onApply: () => context.go(AppRoutes.applicantApply),
                        ),
                        const SizedBox(height: 16),

                        // 4 States Body
                        if (state.isLoading && state.cases.isEmpty)
                          const Column(
                            children: [
                              SkeletonCard(height: 120),
                              SizedBox(height: 12),
                              SkeletonList(
                                itemCount: 3,
                                padding: EdgeInsets.zero,
                              ),
                            ],
                          )
                        else if (state.error != null && state.cases.isEmpty)
                          ErrorState(
                            message: state.error!.message,
                            onRetry: () => ref
                                .read(applicantHomeControllerProvider.notifier)
                                .load(),
                          )
                        else if (state.cases.isEmpty)
                          EmptyState(
                            icon: Icons.volunteer_activism_outlined,
                            title: 'No applications yet',
                            message:
                                'Submit your first request in Urdu, Roman Urdu, or English to receive assistance.',
                            actionLabel: 'Apply for assistance',
                            onActionPressed: () =>
                                context.go(AppRoutes.applicantApply),
                          )
                        else ...[
                          // Active Case Card
                          if (state.latestActiveCase != null) ...[
                            const SectionHeader(title: 'Active Case'),
                            _ActiveCaseHighlightCard(
                              application: state.latestActiveCase!,
                              onTap: () => context.go(
                                AppRoutes.applicantCaseDetailPath(
                                  state.latestActiveCase!.id,
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                          ],

                          // Small Stat Row (Active, Needs update, Completed)
                          Row(
                            children: [
                              Expanded(
                                child: StatTile(
                                  title: 'Active',
                                  count: state.activeCount,
                                  icon: Icons.hourglass_top_rounded,
                                  iconColor: theme.colorScheme.primary,
                                  onTap: () =>
                                      context.go(AppRoutes.applicantCases),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: StatTile(
                                  title: 'Needs update',
                                  count: state.needsUpdateCount,
                                  icon: Icons.edit_note_rounded,
                                  iconColor: appTheme.statusObjectionRaised,
                                  onTap: () =>
                                      context.go(AppRoutes.applicantCases),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: StatTile(
                                  title: 'Completed',
                                  count: state.completedCount,
                                  icon: Icons.done_all_rounded,
                                  iconColor: appTheme.statusCompleted,
                                  onTap: () =>
                                      context.go(AppRoutes.applicantCases),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 20),

                          // Recent Cases List (up to 3)
                          SectionHeader(
                            title: 'Recent Cases',
                            actionLabel: 'View all',
                            onActionPressed: () =>
                                context.go(AppRoutes.applicantCases),
                          ),
                          ...state.recentCases.map(
                            (app) => Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: CaseCard(
                                ticketId: app.ticketId,
                                crisisType:
                                    app.crisisType?.toApi() ?? 'food',
                                status: app.workflowStatus.toApi(),
                                date: app.createdAt.toLocal(),
                                summary: app.locationNormalized ??
                                    app.crisisType?.displayLabel ??
                                    'Assistance request',
                                onTap: () => context.go(
                                  AppRoutes.applicantCaseDetailPath(app.id),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ApplyNowCard extends StatelessWidget {
  const _ApplyNowCard({required this.onApply});

  final VoidCallback onApply;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: appTheme.borderColor),
        boxShadow: appTheme.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: appTheme.primarySoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.add_circle_outline_rounded,
                  color: theme.colorScheme.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Need help? Apply now',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Request food, medical, flood, or cash support.',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          AppButton(
            label: 'Start new application',
            icon: Icons.arrow_forward_rounded,
            onPressed: onApply,
          ),
        ],
      ),
    );
  }
}

class _ActiveCaseHighlightCard extends StatelessWidget {
  const _ActiveCaseHighlightCard({
    required this.application,
    required this.onTap,
  });

  final Application application;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Ink(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: theme.colorScheme.primary.withOpacity(0.35),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      application.ticketId,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  StatusChip(status: application.workflowStatus.toApi()),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                application.locationNormalized ??
                    application.crisisType?.displayLabel ??
                    'Application in progress',
                style: theme.textTheme.bodyMedium,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              if (application.assignedVolunteerName != null) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    Icon(
                      Icons.person_pin_circle_outlined,
                      size: 16,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Volunteer: ${application.assignedVolunteerName}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(
                    'View details',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: appTheme.primaryDeep,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: appTheme.primaryDeep,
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
