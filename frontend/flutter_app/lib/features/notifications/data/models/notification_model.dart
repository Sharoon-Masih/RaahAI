import 'package:flutter/foundation.dart';

import '../../../../core/network/pagination_meta.dart';

/// Single notification record matching `NotificationResponse` in backend v2.
@immutable
class NotificationItem {
  const NotificationItem({
    required this.id,
    this.applicationId,
    required this.eventType,
    required this.title,
    required this.body,
    required this.data,
    required this.deliveryStatus,
    required this.isRead,
    required this.createdAt,
  });

  final String id;
  final String? applicationId;
  final String eventType;
  final String title;
  final String body;
  final Map<String, dynamic> data;
  final String deliveryStatus;
  final bool isRead;
  final DateTime createdAt;

  String? get dispatchId => data['dispatch_id']?.toString();

  factory NotificationItem.fromJson(Map<String, dynamic> json) {
    final rawData = json['data'];
    return NotificationItem(
      id: (json['id'] ?? '').toString(),
      applicationId: json['application_id']?.toString(),
      eventType: (json['event_type'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      body: (json['body'] ?? '').toString(),
      data: rawData is Map<String, dynamic>
          ? rawData
          : (rawData is Map
              ? Map<String, dynamic>.from(rawData)
              : const <String, dynamic>{}),
      deliveryStatus: (json['delivery_status'] ?? 'SENT').toString(),
      isRead: json['is_read'] as bool? ?? false,
      createdAt: DateTime.tryParse((json['created_at'] ?? '').toString()) ??
          DateTime.now(),
    );
  }

  NotificationItem copyWith({bool? isRead}) {
    return NotificationItem(
      id: id,
      applicationId: applicationId,
      eventType: eventType,
      title: title,
      body: body,
      data: data,
      deliveryStatus: deliveryStatus,
      isRead: isRead ?? this.isRead,
      createdAt: createdAt,
    );
  }
}

/// Paginated response wrapper for `GET /notifications`.
@immutable
class NotificationListPage {
  const NotificationListPage({
    required this.unreadCount,
    required this.pagination,
    required this.items,
  });

  final int unreadCount;
  final PaginationMeta pagination;
  final List<NotificationItem> items;

  factory NotificationListPage.fromJson(Map<String, dynamic> json) {
    final rawPagination = json['pagination'];
    final rawList = json['data'];

    return NotificationListPage(
      unreadCount: (json['unread_count'] as num?)?.toInt() ?? 0,
      pagination: rawPagination is Map<String, dynamic>
          ? PaginationMeta.fromJson(rawPagination)
          : const PaginationMeta(
              page: 1,
              limit: 20,
              totalRecords: 0,
              totalPages: 0,
              hasNext: false,
              hasPrev: false,
            ),
      items: rawList is List
          ? rawList
              .whereType<Map<dynamic, dynamic>>()
              .map((m) => NotificationItem.fromJson(Map<String, dynamic>.from(m)))
              .toList()
          : const [],
    );
  }
}
