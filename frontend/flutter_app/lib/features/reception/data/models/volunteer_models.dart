import 'package:raahai/core/network/pagination_meta.dart';

/// Volunteer profile and availability summary returned by `/volunteers`.
class Volunteer {
  const Volunteer({
    required this.id,
    this.userId,
    required this.fullName,
    required this.phone,
    this.email,
    required this.city,
    this.area,
    this.skills = const [],
    this.isAvailable = true,
    this.activeAssignmentsCount = 0,
    this.createdAt,
  });

  final String id;
  final String? userId;
  final String fullName;
  final String phone;
  final String? email;
  final String city;
  final String? area;
  final List<String> skills;
  final bool isAvailable;
  final int activeAssignmentsCount;
  final DateTime? createdAt;

  bool get hasLoginAccount => userId != null && userId!.isNotEmpty;

  factory Volunteer.fromJson(Map<String, dynamic> json) {
    final rawSkills = json['skills'];
    return Volunteer(
      id: (json['id'] ?? '').toString(),
      userId: json['user_id']?.toString(),
      fullName: (json['full_name'] ?? '').toString(),
      phone: (json['phone'] ?? '').toString(),
      email: json['email']?.toString(),
      city: (json['city'] ?? '').toString(),
      area: json['area']?.toString(),
      skills: rawSkills is List
          ? rawSkills.map((e) => e.toString()).toList(growable: false)
          : const [],
      isAvailable: json['is_available'] as bool? ?? true,
      activeAssignmentsCount:
          (json['active_assignments_count'] as num?)?.toInt() ?? 0,
      createdAt: _parseDate(json['created_at']),
    );
  }
}

/// Paginated list of volunteers from `GET /volunteers`.
class VolunteerListPage {
  const VolunteerListPage({
    required this.pagination,
    required this.data,
  });

  final PaginationMeta pagination;
  final List<Volunteer> data;

  factory VolunteerListPage.fromJson(Map<String, dynamic> json) {
    final rawData = json['data'];
    return VolunteerListPage(
      pagination: PaginationMeta.fromJson(
        (json['pagination'] as Map?)?.cast<String, dynamic>() ?? const {},
      ),
      data: rawData is List
          ? rawData
              .whereType<Map<dynamic, dynamic>>()
              .map((e) => Volunteer.fromJson(e.cast<String, dynamic>()))
              .toList(growable: false)
          : const [],
    );
  }
}

/// Request payload for `POST /volunteers`.
class CreateVolunteerInput {
  const CreateVolunteerInput({
    required this.fullName,
    required this.phone,
    this.email,
    required this.city,
    this.area,
    this.skills = const [],
    this.isAvailable = true,
    this.password,
  });

  final String fullName;
  final String phone;
  final String? email;
  final String city;
  final String? area;
  final List<String> skills;
  final bool isAvailable;
  final String? password;

  Map<String, dynamic> toJson() => {
        'full_name': fullName.trim(),
        'phone': phone.trim(),
        if (email != null && email!.trim().isNotEmpty) 'email': email?.trim(),
        'city': city.trim(),
        if (area != null && area!.trim().isNotEmpty) 'area': area?.trim(),
        'skills': skills.map((s) => s.trim()).where((s) => s.isNotEmpty).toList(),
        'is_available': isAvailable,
        if (password != null && password!.isNotEmpty) 'password': password,
      };
}

/// Request payload for `PATCH /volunteers/{id}`.
class UpdateVolunteerInput {
  const UpdateVolunteerInput({
    this.fullName,
    this.phone,
    this.email,
    this.city,
    this.area,
    this.skills,
    this.isAvailable,
  });

  final String? fullName;
  final String? phone;
  final String? email;
  final String? city;
  final String? area;
  final List<String>? skills;
  final bool? isAvailable;

  Map<String, dynamic> toJson() => {
        if (fullName != null) 'full_name': fullName?.trim(),
        if (phone != null) 'phone': phone?.trim(),
        if (email != null) 'email': email?.trim(),
        if (city != null) 'city': city?.trim(),
        if (area != null) 'area': area?.trim(),
        if (skills != null)
          'skills':
              skills!.map((s) => s.trim()).where((s) => s.isNotEmpty).toList(),
        if (isAvailable != null) 'is_available': isAvailable,
      };
}

/// Request payload for `POST /volunteers/{id}/account`.
class CreateVolunteerAccountInput {
  const CreateVolunteerAccountInput({required this.password});

  final String password;

  Map<String, dynamic> toJson() => {'password': password};
}

DateTime? _parseDate(dynamic value) {
  if (value == null) return null;
  return DateTime.tryParse(value.toString());
}
