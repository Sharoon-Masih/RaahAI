import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_theme_extension.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/error_state.dart';
import '../../../core/widgets/search_bar_field.dart';
import '../../../core/widgets/skeleton_box.dart';
import '../../../core/widgets/stat_tile.dart';
import '../../../core/widgets/staggered_entry.dart';
import '../../../core/widgets/volunteer_tile.dart';
import '../application/volunteers_controller.dart';
import '../data/models/volunteer_models.dart';

/// Screen listing field volunteers with search, city/availability filters,
/// workload capacity indicators, and quick dispatch shortcuts (`/reception/volunteers`).
class VolunteersScreen extends ConsumerStatefulWidget {
  const VolunteersScreen({super.key});

  @override
  ConsumerState<VolunteersScreen> createState() => _VolunteersScreenState();
}

class _VolunteersScreenState extends ConsumerState<VolunteersScreen> {
  final _scrollController = ScrollController();
  final _searchController = TextEditingController();

  static const _majorCities = [
    'All Cities',
    'Karachi',
    'Lahore',
    'Islamabad',
    'Rawalpindi',
    'Faisalabad',
    'Multan',
    'Peshawar',
    'Quetta',
    'Hyderabad',
  ];

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 200) {
      ref.read(volunteersControllerProvider.notifier).loadMore();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;
    final state = ref.watch(volunteersControllerProvider);
    final controller = ref.read(volunteersControllerProvider.notifier);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Volunteers Directory'),
        centerTitle: false,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh directory',
            onPressed: () => controller.refresh(),
          ),
          const SizedBox(width: 8),
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: AppButton(
              label: 'Add Volunteer',
              fullWidth: false,
              icon: Icons.person_add_rounded,
              variant: AppButtonVariant.gradientPrimary,
              onPressed: () => context.go(AppRoutes.receptionVolunteersNew),
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => controller.refresh(),
        child: ListView(
          controller: _scrollController,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          children: [
            // Top Hero Summary Stats
            LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 680;
                final tiles = [
                  StatTile(
                    title: 'Total Volunteers',
                    count: state.totalRecords,
                    icon: Icons.groups_rounded,
                    iconColor: theme.colorScheme.primary,
                  ),
                  StatTile(
                    title: 'Available Now',
                    count: state.availableCount,
                    icon: Icons.check_circle_rounded,
                    iconColor: appTheme.statusApproved,
                  ),
                  StatTile(
                    title: 'Active Missions',
                    count: state.totalActiveMissions,
                    icon: Icons.local_shipping_rounded,
                    iconColor: appTheme.statusInProgress,
                  ),
                ];

                if (isWide) {
                  return Row(
                    children: [
                      for (var i = 0; i < tiles.length; i++) ...[
                        if (i > 0) const SizedBox(width: 14),
                        Expanded(child: tiles[i]),
                      ],
                    ],
                  );
                }

                return Column(
                  children: [
                    for (var i = 0; i < tiles.length; i++) ...[
                      if (i > 0) const SizedBox(height: 10),
                      tiles[i],
                    ],
                  ],
                );
              },
            ),
            const SizedBox(height: 20),

            // Search bar
            SearchBarField(
              controller: _searchController,
              hintText: 'Search volunteers by name, phone, or area...',
              onChanged: (val) => controller.setSearch(val),
            ),
            const SizedBox(height: 14),

            // Filter row: Availability and City Dropdown
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                // Availability Filter Chips
                ChoiceChip(
                  label: const Text('All Status'),
                  selected: state.selectedAvailability == null,
                  onSelected: (_) => controller.setAvailability(null),
                ),
                ChoiceChip(
                  label: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: appTheme.statusApproved,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Text('Available Only'),
                    ],
                  ),
                  selected: state.selectedAvailability == true,
                  onSelected: (selected) =>
                      controller.setAvailability(selected ? true : null),
                ),
                ChoiceChip(
                  label: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: appTheme.statusPendingReview,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Text('On Mission / Busy'),
                    ],
                  ),
                  selected: state.selectedAvailability == false,
                  onSelected: (selected) =>
                      controller.setAvailability(selected ? false : null),
                ),

                const SizedBox(width: 8),

                // City Selector Dropdown
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: appTheme.borderColor),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: state.selectedCity ?? 'All Cities',
                      icon: const Icon(Icons.arrow_drop_down_rounded),
                      items: _majorCities.map((city) {
                        return DropdownMenuItem<String>(
                          value: city,
                          child: Text(
                            city,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        );
                      }).toList(),
                      onChanged: (val) => controller.setCity(val),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // Content List
            if (state.isLoading)
              _buildLoadingSkeletons()
            else if (state.errorMessage != null)
              ErrorState(
                message: state.errorMessage!,
                onRetry: () => controller.refresh(),
              )
            else if (state.volunteers.isEmpty)
              EmptyState(
                icon: Icons.person_search_rounded,
                title: 'No Volunteers Found',
                message: state.searchQuery.isNotEmpty ||
                        state.selectedCity != null ||
                        state.selectedAvailability != null
                    ? 'No field volunteers match the current search or filters. Try clearing your filters or adding a new volunteer.'
                    : 'No volunteers registered in the system yet. Click "Add Volunteer" to register field personnel.',
                actionLabel: state.searchQuery.isNotEmpty ||
                        state.selectedCity != null ||
                        state.selectedAvailability != null
                    ? 'Reset Filters'
                    : 'Add Volunteer',
                onActionPressed: () {
                  if (state.searchQuery.isNotEmpty ||
                      state.selectedCity != null ||
                      state.selectedAvailability != null) {
                    _searchController.clear();
                    controller.setSearch('');
                    controller.setCity(null);
                    controller.setAvailability(null);
                  } else {
                    context.go(AppRoutes.receptionVolunteersNew);
                  }
                },
              )
            else
              ...[
                // List of Volunteers with staggered entrance animation
                for (var i = 0; i < state.volunteers.length; i++) ...[
                  StaggeredEntryItem(
                    index: i,
                    child: _buildVolunteerCard(context, state.volunteers[i], theme, appTheme),
                  ),
                  const SizedBox(height: 10),
                ],

                // Load more spinner
                if (state.isFetchingMore)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Center(child: CircularProgressIndicator()),
                  ),

                const SizedBox(height: 40),
              ],
          ],
        ),
      ),
    );
  }

  Widget _buildVolunteerCard(
    BuildContext context,
    Volunteer volunteer,
    ThemeData theme,
    AppThemeExtension appTheme,
  ) {
    return VolunteerTile(
      heroTag: 'volunteer-avatar-${volunteer.id}',
      name: volunteer.fullName,
      phone: volunteer.phone,
      city: volunteer.area != null && volunteer.area!.isNotEmpty
          ? '${volunteer.city} (${volunteer.area})'
          : volunteer.city,
      skills: volunteer.skills,
      activeAssignmentsCount: volunteer.activeAssignmentsCount,
      isAvailable: volunteer.isAvailable,
      onTap: () =>
          context.go(AppRoutes.receptionVolunteerDetailPath(volunteer.id)),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (volunteer.hasLoginAccount)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: appTheme.statusApproved.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.verified_user_rounded,
                    size: 13,
                    color: appTheme.statusApproved,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Portal User',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: appTheme.statusApproved,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(width: 8),
          const Icon(Icons.chevron_right_rounded, size: 20),
        ],
      ),
    );
  }

  Widget _buildLoadingSkeletons() {
    return Column(
      children: List.generate(
        6,
        (_) => const Padding(
          padding: EdgeInsets.only(bottom: 12),
          child: SkeletonBox(height: 84, width: double.infinity, borderRadius: 16),
        ),
      ),
    );
  }
}
