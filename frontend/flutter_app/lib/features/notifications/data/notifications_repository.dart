import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/app_exception.dart';
import '../../../core/network/dio_client.dart';
import 'models/notification_model.dart';

/// Provider for [NotificationsRepository].
final notificationsRepositoryProvider = Provider<NotificationsRepository>((ref) {
  return NotificationsRepository(ref.watch(dioProvider));
});

/// Repository wrapping `/notifications` list and read-state endpoints.
class NotificationsRepository {
  NotificationsRepository(this._dio);

  final Dio _dio;

  /// Fetches paginated notifications and current `unread_count` via `GET /notifications`.
  Future<NotificationListPage> listNotifications({
    bool unreadOnly = false,
    int page = 1,
    int limit = 20,
  }) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/notifications',
        queryParameters: <String, dynamic>{
          'unread_only': unreadOnly,
          'page': page,
          'limit': limit,
        },
      );
      return NotificationListPage.fromJson(
        response.data ?? const <String, dynamic>{},
      );
    } catch (e) {
      throw AppException.from(e);
    }
  }

  /// Marks a single notification read via `PATCH /notifications/{id}/read`.
  Future<NotificationItem> markRead(String notificationId) async {
    try {
      final response = await _dio.patch<Map<String, dynamic>>(
        '/notifications/$notificationId/read',
      );
      return NotificationItem.fromJson(
        response.data ?? const <String, dynamic>{},
      );
    } catch (e) {
      throw AppException.from(e);
    }
  }

  /// Marks all notifications for the current user as read via `POST /notifications/read-all`.
  Future<void> markAllRead() async {
    try {
      await _dio.post<dynamic>('/notifications/read-all');
    } catch (e) {
      throw AppException.from(e);
    }
  }
}
