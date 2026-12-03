import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:raahai/core/network/app_exception.dart';
import 'package:raahai/core/network/dio_client.dart';
import 'package:raahai/features/reception/data/models/dashboard_models.dart';

/// Provides [DashboardRepository] backed by the shared [dioProvider].
final dashboardRepositoryProvider = Provider<DashboardRepository>((ref) {
  return DashboardRepository(ref.watch(dioProvider));
});

/// Repository for `GET /dashboard/summary`.
class DashboardRepository {
  DashboardRepository(this._dio);

  final Dio _dio;

  /// `GET /dashboard/summary` — aggregated SQL dashboard statistics.
  Future<DashboardSummary> getSummary() async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/dashboard/summary',
      );
      return DashboardSummary.fromJson(response.data ?? const {});
    } catch (e) {
      throw AppException.from(e);
    }
  }
}
