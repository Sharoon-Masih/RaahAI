import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/app_exception.dart';
import '../../../core/network/pagination_meta.dart';
import '../../auth/application/logout_controller.dart';
import '../../auth/application/session_controller.dart';
import '../data/models/notification_model.dart';
import '../data/notifications_repository.dart';
import 'push_message_handler.dart';

/// State for the user's notification inbox and live unread badge count.
@immutable
class NotificationsState {
  const NotificationsState({
    this.items = const [],
    this.unreadCount = 0,
    this.pagination,
    this.isLoading = false,
    this.isLoadingMore = false,
    this.isMarkingAll = false,
    this.error,
  });

  final List<NotificationItem> items;
  final int unreadCount;
  final PaginationMeta? pagination;
  final bool isLoading;
  final bool isLoadingMore;
  final bool isMarkingAll;
  final AppException? error;

  bool get hasMore => pagination?.hasNext ?? false;

  NotificationsState copyWith({
    List<NotificationItem>? items,
    int? unreadCount,
    PaginationMeta? pagination,
    bool? isLoading,
    bool? isLoadingMore,
    bool? isMarkingAll,
    AppException? error,
    bool clearError = false,
  }) {
    return NotificationsState(
      items: items ?? this.items,
      unreadCount: unreadCount ?? this.unreadCount,
      pagination: pagination ?? this.pagination,
      isLoading: isLoading ?? this.isLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      isMarkingAll: isMarkingAll ?? this.isMarkingAll,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

/// Manages notification list pagination, unread badge count, mark-one/all-read,
/// and automatic refreshes on push arrival or app resume.
class NotificationsController extends StateNotifier<NotificationsState> {
  NotificationsController(this._ref, this._repository)
      : super(const NotificationsState());

  final Ref _ref;
  final NotificationsRepository _repository;

  /// Fetches page 1 of notifications (used on initial load, pull-to-refresh,
  /// foreground push arrival, and app resume).
  Future<void> refresh({bool showLoading = false}) async {
    if (!_ref.read(sessionControllerProvider).isSignedIn) return;
    if (showLoading) {
      state = state.copyWith(isLoading: true, clearError: true);
    } else {
      state = state.copyWith(clearError: true);
    }

    try {
      final page = await _repository.listNotifications(page: 1, limit: 20);
      if (!mounted) return;
      state = state.copyWith(
        items: page.items,
        unreadCount: page.unreadCount,
        pagination: page.pagination,
        isLoading: false,
        clearError: true,
      );
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(
        isLoading: false,
        error: AppException.from(e),
      );
    }
  }

  /// Loads the next page of notifications for infinite scrolling.
  Future<void> loadMore() async {
    if (!state.hasMore || state.isLoadingMore || state.isLoading) return;
    final nextPage = (state.pagination?.page ?? 1) + 1;
    state = state.copyWith(isLoadingMore: true);

    try {
      final page = await _repository.listNotifications(page: nextPage, limit: 20);
      if (!mounted) return;
      state = state.copyWith(
        items: [...state.items, ...page.items],
        unreadCount: page.unreadCount,
        pagination: page.pagination,
        isLoadingMore: false,
      );
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(
        isLoadingMore: false,
        error: AppException.from(e),
      );
    }
  }

  /// Marks a single notification read and syncs `unreadCount`.
  Future<void> markOneRead(String notificationId) async {
    final idx = state.items.indexWhere((item) => item.id == notificationId);
    final wasUnread = idx != -1 && !state.items[idx].isRead;

    try {
      final updated = await _repository.markRead(notificationId);
      if (!mounted) return;

      final nextItems = [
        for (final item in state.items)
          if (item.id == notificationId) updated else item,
      ];
      final nextUnread =
          wasUnread && state.unreadCount > 0 ? state.unreadCount - 1 : state.unreadCount;

      state = state.copyWith(
        items: nextItems,
        unreadCount: nextUnread,
      );
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(error: AppException.from(e));
    }
  }

  /// Marks all notifications read and resets `unreadCount` to 0.
  Future<void> markAllRead() async {
    if (state.isMarkingAll) return;
    state = state.copyWith(isMarkingAll: true, clearError: true);

    try {
      await _repository.markAllRead();
      if (!mounted) return;
      state = state.copyWith(
        items: state.items.map((item) => item.copyWith(isRead: true)).toList(),
        unreadCount: 0,
        isMarkingAll: false,
      );
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(
        isMarkingAll: false,
        error: AppException.from(e),
      );
    }
  }
}

/// Primary notifications controller provider. Automatically resets on logout
/// (`sessionEpochProvider`) and refreshes on sign-in or incoming foreground push.
final notificationsControllerProvider =
    StateNotifierProvider<NotificationsController, NotificationsState>((ref) {
  ref.watch(sessionEpochProvider);
  final repo = ref.watch(notificationsRepositoryProvider);
  final controller = NotificationsController(ref, repo);

  ref.listen<SessionState>(
    sessionControllerProvider,
    (prev, next) {
      if (next.isSignedIn && prev?.isSignedIn != true) {
        controller.refresh(showLoading: true);
      }
    },
    fireImmediately: true,
  );

  ref.listen<int>(
    pushReceivedTickProvider,
    (prev, next) {
      if (prev != null && next != prev) {
        controller.refresh();
      }
    },
  );

  return controller;
});

/// Live unread notification badge count derived from [notificationsControllerProvider].
final unreadNotificationsCountProvider = Provider<int>((ref) {
  return ref.watch(
    notificationsControllerProvider.select((s) => s.unreadCount),
  );
});
