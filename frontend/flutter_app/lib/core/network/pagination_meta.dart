import 'package:flutter/foundation.dart';

/// Shared pagination metadata envelope returned by paginated v2 endpoints.
@immutable
class PaginationMeta {
  const PaginationMeta({
    required this.page,
    required this.limit,
    required this.totalRecords,
    required this.totalPages,
    required this.hasNext,
    required this.hasPrev,
  });

  final int page;
  final int limit;
  final int totalRecords;
  final int totalPages;
  final bool hasNext;
  final bool hasPrev;

  factory PaginationMeta.fromJson(Map<String, dynamic> json) {
    return PaginationMeta(
      page: (json['page'] as num?)?.toInt() ?? 1,
      limit: (json['limit'] as num?)?.toInt() ?? 20,
      totalRecords: (json['total_records'] as num?)?.toInt() ?? 0,
      totalPages: (json['total_pages'] as num?)?.toInt() ?? 0,
      hasNext: json['has_next'] as bool? ?? false,
      hasPrev: json['has_prev'] as bool? ?? false,
    );
  }
}
