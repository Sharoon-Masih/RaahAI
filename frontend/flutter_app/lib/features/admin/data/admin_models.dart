import 'package:flutter/foundation.dart';

import '../../../core/network/pagination_meta.dart';
import '../../auth/data/models/user_model.dart';

/// Role filter tab options for Admin Users Directory.
enum AdminRoleFilter {
  all,
  reception,
  admin,
  volunteer,
  applicant;

  String get label {
    switch (this) {
      case AdminRoleFilter.all:
        return 'All Roles';
      case AdminRoleFilter.reception:
        return 'Reception';
      case AdminRoleFilter.admin:
        return 'Admin';
      case AdminRoleFilter.volunteer:
        return 'Volunteer';
      case AdminRoleFilter.applicant:
        return 'Applicant';
    }
  }

  UserRole? toUserRole() {
    switch (this) {
      case AdminRoleFilter.all:
        return null;
      case AdminRoleFilter.reception:
        return UserRole.reception;
      case AdminRoleFilter.admin:
        return UserRole.admin;
      case AdminRoleFilter.volunteer:
        return UserRole.volunteer;
      case AdminRoleFilter.applicant:
        return UserRole.applicant;
    }
  }
}

/// Active status filter tab options.
enum AdminStatusFilter {
  all,
  activeOnly,
  inactiveOnly;

  String get label {
    switch (this) {
      case AdminStatusFilter.all:
        return 'All Statuses';
      case AdminStatusFilter.activeOnly:
        return 'Active';
      case AdminStatusFilter.inactiveOnly:
        return 'Deactivated';
    }
  }
}

/// Filter criteria for querying `/users`.
@immutable
class AdminUsersFilter {
  const AdminUsersFilter({
    this.role = AdminRoleFilter.all,
    this.status = AdminStatusFilter.all,
    this.searchQuery = '',
    this.page = 1,
    this.limit = 20,
  });

  final AdminRoleFilter role;
  final AdminStatusFilter status;
  final String searchQuery;
  final int page;
  final int limit;

  Map<String, dynamic> toQueryParameters() {
    final params = <String, dynamic>{
      'page': page,
      'limit': limit,
    };
    final userRole = role.toUserRole();
    if (userRole != null) {
      params['role'] = userRole.toApi();
    }
    return params;
  }

  AdminUsersFilter copyWith({
    AdminRoleFilter? role,
    AdminStatusFilter? status,
    String? searchQuery,
    int? page,
    int? limit,
  }) {
    return AdminUsersFilter(
      role: role ?? this.role,
      status: status ?? this.status,
      searchQuery: searchQuery ?? this.searchQuery,
      page: page ?? this.page,
      limit: limit ?? this.limit,
    );
  }
}

/// Paginated user list returned by `GET /users`.
@immutable
class AdminUsersPage {
  const AdminUsersPage({
    required this.pagination,
    required this.data,
  });

  final PaginationMeta pagination;
  final List<User> data;

  factory AdminUsersPage.fromJson(Map<String, dynamic> json) {
    final paginationJson = json['pagination'] as Map<String, dynamic>? ?? {};
    final rawList = json['data'] as List<dynamic>? ?? const [];
    return AdminUsersPage(
      pagination: PaginationMeta.fromJson(paginationJson),
      data: rawList
          .whereType<Map<String, dynamic>>()
          .map(User.fromJson)
          .toList(),
    );
  }
}

/// Request payload for creating new staff via `POST /users/staff`.
@immutable
class CreateStaffInput {
  const CreateStaffInput({
    required this.fullName,
    this.email,
    this.phone,
    required this.password,
    this.role = UserRole.reception,
    this.city,
  });

  final String fullName;
  final String? email;
  final String? phone;
  final String password;
  final UserRole role;
  final String? city;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'full_name': fullName.trim(),
      if (email != null && email!.trim().isNotEmpty)
        'email': email!.trim().toLowerCase(),
      if (phone != null && phone!.trim().isNotEmpty)
        'phone': phone!.trim(),
      'password': password,
      'role': role.toApi(),
      if (city != null && city!.trim().isNotEmpty)
        'city': city!.trim(),
    };
  }
}
