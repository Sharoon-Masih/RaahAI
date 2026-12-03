import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/widgets/app_dropdown.dart';
import '../../../core/widgets/case_card.dart';
import '../../../core/widgets/staggered_entry.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/error_state.dart';
import '../../../core/widgets/filter_chips_bar.dart';
import '../../../core/widgets/skeleton_box.dart';
import '../application/my_applications_controller.dart';
import '../data/models/application_enums.dart';

/// Applicant "My applications" list (`/applicant/cases`) with status group chips,
/// crisis type filter, infinite scroll, pull-to-refresh, and 4 screen states.
class MyApplicationsScreen extends ConsumerStatefulWidget {
  const MyApplicationsScreen({super.key});

  @override
  ConsumerState<MyApplicationsScreen> createState() =>
      _MyApplicationsScreenState();
}

class _MyApplicationsScreenState extends ConsumerState<MyApplicationsScreen> {
  final _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final state = ref.read(myApplicationsControllerProvider);
      if (state.items.isEmpty && !state.isLoading) {
        ref.read(myApplicationsControllerProvider.notifier).refresh();
      }
    });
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
      ref.read(myApplicationsControllerProvider.notifier).loadMore();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(myApplicationsControllerProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('My Cases'),
        actions: [
          if (state.hasActiveFilter)
            TextButton(
              onPressed: () => ref
                  .read(myApplicationsControllerProvider.notifier)
                  .clearFilters(),
              child: const Text('Clear'),
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Filters Header
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      FilterChipsBar<ApplicantStatusGroup>(
                        options: ApplicantStatusGroup.values,
                        selectedOption: state.statusGroup,
                        labelBuilder: (g) => g.label,
                        onSelected: (g) => ref
                            .read(myApplicationsControllerProvider.notifier)
                            .setStatusGroup(g),
                      ),
                      const SizedBox(height: 10),
                      AppDropdown<CrisisType?>(
                        value: state.crisisType,
                        labelText: 'Crisis type',
                        prefixIcon: const Icon(Icons.category_outlined),
                        items: [
                          const DropdownMenuItem<CrisisType?>(
                            value: null,
                            child: Text('All crisis types'),
                          ),
                          ...CrisisType.values.map(
                            (t) => DropdownMenuItem<CrisisType?>(
                              value: t,
                              child: Text(t.displayLabel),
                            ),
                          ),
                        ],
                        onChanged: (t) => ref
                            .read(myApplicationsControllerProvider.notifier)
                            .setCrisisType(t),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),

                // List Body
                Expanded(
                  child: _buildBody(context, state),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context, MyApplicationsState state) {
    if (state.isLoading && state.items.isEmpty) {
      return const SkeletonList(itemCount: 4);
    }

    if (state.error != null && state.items.isEmpty) {
      return ErrorState(
        message: state.error!.message,
        onRetry: () =>
            ref.read(myApplicationsControllerProvider.notifier).refresh(),
      );
    }

    if (state.items.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => ref
            .read(myApplicationsControllerProvider.notifier)
            .refresh(showLoading: false),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            const SizedBox(height: 48),
            EmptyState(
              icon: Icons.folder_open_rounded,
              title: state.hasActiveFilter
                  ? 'No matching applications'
                  : 'No applications yet',
              message: state.hasActiveFilter
                  ? 'Try clearing your status or crisis filters.'
                  : 'Submit your first help request to track its progress here.',
              actionLabel: state.hasActiveFilter ? 'Clear filters' : 'Apply now',
              onActionPressed: state.hasActiveFilter
                  ? () => ref
                      .read(myApplicationsControllerProvider.notifier)
                      .clearFilters()
                  : () => context.go(AppRoutes.applicantApply),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () => ref
          .read(myApplicationsControllerProvider.notifier)
          .refresh(showLoading: false),
      child: ListView.builder(
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        itemCount: state.items.length + (state.isLoadingMore ? 1 : 0),
        itemBuilder: (context, index) {
          if (index >= state.items.length) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(child: CircularProgressIndicator()),
            );
          }

          final app = state.items[index];
          final summaryParts = <String>[
            if (app.crisisType != null) app.crisisType!.displayLabel,
            if (app.locationNormalized != null &&
                app.locationNormalized!.trim().isNotEmpty)
              app.locationNormalized!.trim(),
            if (app.assignedVolunteerName != null &&
                app.assignedVolunteerName!.trim().isNotEmpty)
              'Volunteer: ${app.assignedVolunteerName}',
          ];

          return StaggeredEntryItem(
            index: index,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: CaseCard(
                ticketId: app.ticketId,
                crisisType: app.crisisType?.toApi() ?? 'food',
                status: app.workflowStatus.toApi(),
                date: app.createdAt.toLocal(),
                summary: summaryParts.isNotEmpty
                    ? summaryParts.join(' • ')
                    : 'Assistance request',
                onTap: () => context.go(AppRoutes.applicantCaseDetailPath(app.id)),
              ),
            ),
          );
        },
      ),
    );
  }
}
