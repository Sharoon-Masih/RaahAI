import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_snackbar.dart';
import '../../../core/widgets/avatar.dart';
import '../../../core/widgets/confirm_dialog.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/error_state.dart';
import '../../../core/widgets/filter_chips_bar.dart';
import '../../../core/widgets/search_bar_field.dart';
import '../../../core/widgets/skeleton_box.dart';
import '../../auth/data/models/user_model.dart';
import '../application/admin_users_controller.dart';
import '../data/admin_models.dart';

/// Screen for administrators to view, filter, search, and manage all user accounts.
class AdminUsersScreen extends ConsumerWidget {
  const AdminUsersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(adminUsersControllerProvider);
    final controller = ref.read(adminUsersControllerProvider.notifier);
    final theme = Theme.of(context);
    final textSecondary = theme.colorScheme.onSurfaceVariant;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: controller.loadUsers,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              // Header sliver
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Users & Staff',
                              style: theme.textTheme.headlineMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Manage accounts, staff roles, and login access permissions',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      AppButton(
                        text: 'New Staff',
                        icon: Icons.person_add_rounded,
                        fullWidth: false,
                        height: 42,
                        onPressed: () => context.push(AppRoutes.adminStaffNew),
                      ),
                    ],
                  ),
                ),
              ),

              // Search & Filter sliver
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SearchBarField(
                        hintText: 'Search by name, email, phone, or city...',
                        initialValue: state.filter.searchQuery,
                        onChanged: controller.setSearchQuery,
                      ),
                      const SizedBox(height: 12),
                      FilterChipsBar<AdminRoleFilter>(
                        options: AdminRoleFilter.values,
                        selectedOption: state.filter.role,
                        labelBuilder: (role) => role.label,
                        onSelected: controller.setRoleFilter,
                      ),
                      const SizedBox(height: 8),
                      FilterChipsBar<AdminStatusFilter>(
                        options: AdminStatusFilter.values,
                        selectedOption: state.filter.status,
                        labelBuilder: (status) => status.label,
                        onSelected: controller.setStatusFilter,
                      ),
                    ],
                  ),
                ),
              ),

              // List content sliver
              if (state.isLoading && state.users.isEmpty)
                SliverPadding(
                  padding: const EdgeInsets.all(20),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) => const Padding(
                        padding: EdgeInsets.only(bottom: 12),
                        child: SkeletonBox(height: 110, borderRadius: 16),
                      ),
                      childCount: 4,
                    ),
                  ),
                )
              else if (state.errorMessage != null && state.users.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: ErrorState(
                        message: state.errorMessage!,
                        onRetry: controller.loadUsers,
                      ),
                    ),
                  ),
                )
              else if (state.filteredUsers.isEmpty)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: EmptyState(
                        title: 'No users found',
                        message: 'Try adjusting your search criteria or role filters.',
                        icon: Icons.people_outline_rounded,
                      ),
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        final user = state.filteredUsers[index];
                        final isToggling = state.statusTogglingUserId == user.id;

                        return Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: _UserCard(
                            user: user,
                            isToggling: isToggling,
                            onToggleStatus: (newStatus) async {
                              final action = newStatus ? 'Activate' : 'Deactivate';
                              final confirmed = await ConfirmDialog.show(
                                context,
                                title: '$action User Account',
                                content: newStatus
                                    ? 'Are you sure you want to activate ${user.fullName}? They will be able to sign in.'
                                    : 'Are you sure you want to deactivate ${user.fullName}? Their access will be immediately blocked and active sessions revoked.',
                                confirmLabel: action,
                                isDanger: !newStatus,
                              );

                              if (confirmed == true && context.mounted) {
                                final success = await controller.toggleUserStatus(
                                  user.id,
                                  newStatus,
                                );
                                if (context.mounted) {
                                  if (success) {
                                    AppSnackbar.show(
                                      context,
                                      message: '${user.fullName} has been ${newStatus ? 'activated' : 'deactivated'}.',
                                      type: AppSnackbarType.success,
                                    );
                                  } else if (state.errorMessage != null) {
                                    AppSnackbar.show(
                                      context,
                                      message: state.errorMessage!,
                                      type: AppSnackbarType.error,
                                    );
                                  }
                                }
                              }
                            },
                          ),
                        );
                      },
                      childCount: state.filteredUsers.length,
                    ),
                  ),
                ),

              // Pagination controls footer
              if (state.pagination != null && state.pagination!.totalPages > 1)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                    child: _PaginationFooter(
                      currentPage: state.filter.page,
                      totalPages: state.pagination!.totalPages,
                      totalRecords: state.pagination!.totalRecords,
                      onPageChanged: controller.setPage,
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

class _UserCard extends StatelessWidget {
  const _UserCard({
    required this.user,
    required this.isToggling,
    required this.onToggleStatus,
  });

  final User user;
  final bool isToggling;
  final ValueChanged<bool> onToggleStatus;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final textSecondary = theme.colorScheme.onSurfaceVariant;

    return Container(
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: user.isActive ? theme.dividerColor : theme.colorScheme.error.withValues(alpha: 0.3),
        ),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Avatar(
                name: user.fullName,
                radius: 23,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            user.fullName,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                              decoration: user.isActive
                                  ? null
                                  : TextDecoration.lineThrough,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        _RoleBadge(role: user.role),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        _StatusPill(isActive: user.isActive),
                        if (user.city != null && user.city!.isNotEmpty) ...[
                          const SizedBox(width: 8),
                          Icon(Icons.location_on_outlined, size: 14, color: textSecondary),
                          const SizedBox(width: 2),
                          Text(
                            user.city!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: textSecondary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              // Status Switch
              if (isToggling)
                const SizedBox(
                  width: 38,
                  height: 38,
                  child: Center(
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                )
              else
                Tooltip(
                  message: user.isActive ? 'Deactivate account' : 'Activate account',
                  child: Switch.adaptive(
                    value: user.isActive,
                    activeColor: theme.colorScheme.primary,
                    onChanged: (val) => onToggleStatus(val),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(height: 1),
          const SizedBox(height: 10),
          Row(
            children: [
              if (user.email != null && user.email!.isNotEmpty) ...[
                Icon(Icons.email_outlined, size: 15, color: textSecondary),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    user.email!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: textSecondary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ] else ...[
                Text(
                  'No email registered',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: textSecondary,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ],
              const SizedBox(width: 12),
              if (user.phone != null && user.phone!.isNotEmpty) ...[
                Icon(Icons.phone_outlined, size: 15, color: textSecondary),
                const SizedBox(width: 4),
                Text(
                  user.phone!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _RoleBadge extends StatelessWidget {
  const _RoleBadge({required this.role});

  final UserRole role;

  @override
  Widget build(BuildContext context) {
    Color bg;
    Color fg;

    switch (role) {
      case UserRole.admin:
        bg = const Color(0xFFEDE7F6);
        fg = const Color(0xFF673AB7);
        break;
      case UserRole.reception:
        bg = const Color(0xFFE3F2FD);
        fg = const Color(0xFF1976D2);
        break;
      case UserRole.volunteer:
        bg = const Color(0xFFE8F5E9);
        fg = const Color(0xFF2E7D32);
        break;
      case UserRole.applicant:
        bg = const Color(0xFFF5F5F5);
        fg = const Color(0xFF616161);
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        role.displayName,
        style: TextStyle(
          color: fg,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.isActive});

  final bool isActive;

  @override
  Widget build(BuildContext context) {
    final bg = isActive ? const Color(0xFFE8F5E9) : const Color(0xFFFFEBEE);
    final fg = isActive ? const Color(0xFF2E7D32) : const Color(0xFFC62828);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1.5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: fg,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 4),
          Text(
            isActive ? 'Active' : 'Deactivated',
            style: TextStyle(
              color: fg,
              fontSize: 11,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _PaginationFooter extends StatelessWidget {
  const _PaginationFooter({
    required this.currentPage,
    required this.totalPages,
    required this.totalRecords,
    required this.onPageChanged,
  });

  final int currentPage;
  final int totalPages;
  final int totalRecords;
  final ValueChanged<int> onPageChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final textSecondary = theme.colorScheme.onSurfaceVariant;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          'Page $currentPage of $totalPages ($totalRecords total)',
          style: theme.textTheme.bodySmall?.copyWith(
            color: textSecondary,
          ),
        ),
        Row(
          children: [
            IconButton(
              icon: const Icon(Icons.chevron_left_rounded),
              onPressed: currentPage > 1 ? () => onPageChanged(currentPage - 1) : null,
              tooltip: 'Previous page',
            ),
            IconButton(
              icon: const Icon(Icons.chevron_right_rounded),
              onPressed: currentPage < totalPages ? () => onPageChanged(currentPage + 1) : null,
              tooltip: 'Next page',
            ),
          ],
        ),
      ],
    );
  }
}
