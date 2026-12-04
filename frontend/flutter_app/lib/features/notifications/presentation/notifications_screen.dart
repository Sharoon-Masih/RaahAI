import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_theme_extension.dart';
import '../../../core/widgets/app_snackbar.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/error_state.dart';
import '../../../core/widgets/section_header.dart';
import '../../../core/widgets/skeleton_box.dart';
import '../../../core/widgets/staggered_entry.dart';
import '../../auth/application/session_controller.dart';
import '../../auth/data/models/user_model.dart';
import '../application/notifications_controller.dart';
import '../application/push_message_handler.dart';
import '../application/push_payload_router.dart';
import '../data/models/notification_model.dart';

/// Shared Notification Centre (`/notifications`) reachable from every role shell.
/// Groups alerts into Today and Earlier, supports "Mark all read", pull-to-refresh,
/// infinite scroll, and tap-to-read + deep-link navigation.
class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  final _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final state = ref.read(notificationsControllerProvider);
      if (state.items.isEmpty && !state.isLoading) {
        ref
            .read(notificationsControllerProvider.notifier)
            .refresh(showLoading: true);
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
      ref.read(notificationsControllerProvider.notifier).loadMore();
    }
  }

  Future<void> _onTapNotification(NotificationItem item) async {
    if (!item.isRead) {
      await ref
          .read(notificationsControllerProvider.notifier)
          .markOneRead(item.id);
    }
    if (!mounted) return;

    final role = ref.read(sessionControllerProvider).role;
    final appId = item.applicationId;
    final dispatchId = item.dispatchId;
    final ticketId = item.data['ticket_id']?.toString();

    String? targetRoute;
    if ((role == UserRole.reception || role == UserRole.admin) &&
        appId != null &&
        appId.isNotEmpty) {
      targetRoute = AppRoutes.receptionCaseDetailPath(appId);
    } else if (role == UserRole.volunteer) {
      final resolved = await ref
          .read(pushMessageHandlerProvider)
          .resolveTargetRouteForSignedInUser(
            PushPayload(
              eventType: item.eventType,
              applicationId: appId,
              dispatchId: dispatchId,
              ticketId: ticketId,
              title: item.title,
            ),
          );
      if (!mounted) return;
      if (resolved != AppRoutes.notifications) {
        targetRoute = resolved;
      }
    } else {
      final resolved = resolvePushDeepLink(
        PushPayload(
          eventType: item.eventType,
          applicationId: appId,
          dispatchId: dispatchId,
          ticketId: ticketId,
          title: item.title,
        ),
      );
      if (resolved != AppRoutes.notifications) {
        targetRoute = resolved;
      }
    }

    if (targetRoute != null) {
      context.go(targetRoute);
    } else {
      AppSnackbar.showInfo(context, item.title);
    }
  }

  Future<void> _onMarkAllRead() async {
    await ref.read(notificationsControllerProvider.notifier).markAllRead();
    if (!mounted) return;
    final err = ref.read(notificationsControllerProvider).error;
    if (err != null) {
      AppSnackbar.showError(context, err.message);
    } else {
      AppSnackbar.showSuccess(context, 'All notifications marked as read.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(notificationsControllerProvider);
    final theme = Theme.of(context);
    final appTheme = context.appTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Alerts'),
        actions: [
          if (state.unreadCount > 0)
            TextButton.icon(
              onPressed: state.isMarkingAll ? null : _onMarkAllRead,
              icon: state.isMarkingAll
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.done_all_rounded, size: 18),
              label: const Text('Mark all read'),
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: _buildBody(context, theme, appTheme, state),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    ThemeData theme,
    AppThemeExtension appTheme,
    NotificationsState state,
  ) {
    if (state.isLoading && state.items.isEmpty) {
      return const SkeletonList(itemCount: 5);
    }

    if (state.error != null && state.items.isEmpty) {
      return ErrorState(
        message: state.error!.message,
        onRetry: () => ref
            .read(notificationsControllerProvider.notifier)
            .refresh(showLoading: true),
      );
    }

    if (state.items.isEmpty) {
      return RefreshIndicator(
        onRefresh: () =>
            ref.read(notificationsControllerProvider.notifier).refresh(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            SizedBox(height: 80),
            EmptyState(
              icon: Icons.notifications_none_rounded,
              title: 'No notifications yet',
              message:
                  'Updates on your cases, volunteer tasks, and approvals will appear here.',
            ),
          ],
        ),
      );
    }

    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final todayItems = <NotificationItem>[];
    final earlierItems = <NotificationItem>[];

    for (final item in state.items) {
      final localTime = item.createdAt.toLocal();
      if (!localTime.isBefore(todayStart)) {
        todayItems.add(item);
      } else {
        earlierItems.add(item);
      }
    }

    return RefreshIndicator(
      onRefresh: () =>
          ref.read(notificationsControllerProvider.notifier).refresh(),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            controller: _scrollController,
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            children: [
              if (todayItems.isNotEmpty) ...[
                const SectionHeader(title: 'Today'),
                const SizedBox(height: 4),
                for (var i = 0; i < todayItems.length; i++)
                  StaggeredEntryItem(
                    index: i,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _NotificationTile(
                        item: todayItems[i],
                        onTap: () => _onTapNotification(todayItems[i]),
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
              ],
              if (earlierItems.isNotEmpty) ...[
                const SectionHeader(title: 'Earlier'),
                const SizedBox(height: 4),
                for (var i = 0; i < earlierItems.length; i++)
                  StaggeredEntryItem(
                    index: todayItems.length + i,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _NotificationTile(
                        item: earlierItems[i],
                        onTap: () => _onTapNotification(earlierItems[i]),
                      ),
                    ),
                  ),
              ],
              if (state.isLoadingMore)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Center(child: CircularProgressIndicator()),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({
    required this.item,
    required this.onTap,
  });

  final NotificationItem item;
  final VoidCallback onTap;

  (Color color, IconData icon) _styleForEvent(
    ThemeData theme,
    AppThemeExtension appTheme,
    String eventType,
  ) {
    switch (eventType.toUpperCase()) {
      case 'OBJECTION_RAISED':
        return (appTheme.statusObjectionRaised, Icons.edit_note_rounded);
      case 'APPLICATION_APPROVED':
        return (appTheme.statusApproved, Icons.check_circle_outline_rounded);
      case 'VOLUNTEER_ASSIGNED':
        return (appTheme.statusAssigned, Icons.person_pin_circle_outlined);
      case 'APPLICATION_REJECTED':
        return (appTheme.statusRejected, Icons.block_flipped);
      case 'CASE_COMPLETED':
        return (appTheme.statusCompleted, Icons.done_all_rounded);
      case 'TASK_ASSIGNED_TO_VOLUNTEER':
        return (appTheme.statusAssigned, Icons.assignment_ind_outlined);
      case 'TASK_REOPENED_FOR_VOLUNTEER':
        return (appTheme.statusPendingReview, Icons.replay_rounded);
      default:
        return (theme.colorScheme.primary, Icons.notifications_none_rounded);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;
    final (color, icon) = _styleForEvent(theme, appTheme, item.eventType);
    final timeStr = DateFormat('dd MMM, HH:mm').format(item.createdAt.toLocal());

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Ink(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: item.isRead
                ? theme.colorScheme.surface
                : appTheme.primarySoft.withOpacity(0.28),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: item.isRead
                  ? appTheme.borderColor
                  : theme.colorScheme.primary.withOpacity(0.35),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: color.withOpacity(0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, size: 22, color: color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            item.title,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: item.isRead
                                  ? FontWeight.w600
                                  : FontWeight.w800,
                            ),
                          ),
                        ),
                        if (!item.isRead) ...[
                          const SizedBox(width: 8),
                          Container(
                            width: 9,
                            height: 9,
                            decoration: BoxDecoration(
                              color: theme.colorScheme.primary,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (item.body.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        item.body,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.textTheme.bodyMedium?.color
                              ?.withOpacity(0.85),
                        ),
                      ),
                    ],
                    const SizedBox(height: 6),
                    Text(
                      timeStr,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.textTheme.bodySmall?.color,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
