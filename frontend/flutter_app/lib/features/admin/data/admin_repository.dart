import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/app_exception.dart';
import '../../../core/network/dio_client.dart';
import '../../auth/data/models/user_model.dart';
import 'admin_models.dart';

/// Provides [AdminRepository] backed by the shared authenticated [dioProvider].
final adminRepositoryProvider = Provider<AdminRepository>((ref) {
  return AdminRepository(ref.watch(dioProvider));
});

/// Repository managing system users and staff accounts via `/users` API endpoints.
class AdminRepository {
  AdminRepository(this._dio);

  final Dio _dio;

  /// `GET /users` — Paginated list of users with optional role filtering.
  Future<AdminUsersPage> listUsers({
    AdminUsersFilter filter = const AdminUsersFilter(),
  }) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/users',
        queryParameters: filter.toQueryParameters(),
      );
      return AdminUsersPage.fromJson(response.data ?? const {});
    } catch (e) {
      throw AppException.from(e);
    }
  }

  /// `POST /users/staff` — Provision a new staff account (RECEPTION or ADMIN).
  Future<User> createStaff(CreateStaffInput input) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/users/staff',
        data: input.toJson(),
      );
      return User.fromJson(response.data ?? const {});
    } catch (e) {
      throw AppException.from(e);
    }
  }

  /// `PATCH /users/{user_id}/status` — Activate or deactivate user access.
  Future<User> updateUserStatus({
    required String userId,
    required bool isActive,
  }) async {
    try {
      final response = await _dio.patch<Map<String, dynamic>>(
        '/users/$userId/status',
        data: <String, dynamic>{'is_active': isActive},
      );
      return User.fromJson(response.data ?? const {});
    } catch (e) {
      throw AppException.from(e);
    }
  }
}
