import 'package:flutter/foundation.dart';

/// Authenticated RBAC roles defined in RaahAI v2 contract.
enum UserRole {
  applicant,
  volunteer,
  reception,
  admin;

  static UserRole fromApi(String? raw) {
    switch (raw?.toUpperCase().trim()) {
      case 'ADMIN':
        return UserRole.admin;
      case 'RECEPTION':
        return UserRole.reception;
      case 'VOLUNTEER':
        return UserRole.volunteer;
      case 'APPLICANT':
      default:
        return UserRole.applicant;
    }
  }

  String toApi() {
    switch (this) {
      case UserRole.applicant:
        return 'APPLICANT';
      case UserRole.volunteer:
        return 'VOLUNTEER';
      case UserRole.reception:
        return 'RECEPTION';
      case UserRole.admin:
        return 'ADMIN';
    }
  }

  String get displayName {
    switch (this) {
      case UserRole.applicant:
        return 'Applicant';
      case UserRole.volunteer:
        return 'Volunteer';
      case UserRole.reception:
        return 'Reception';
      case UserRole.admin:
        return 'Admin';
    }
  }
}

/// Authenticated user profile matching `/users/me` and auth response payloads.
@immutable
class User {
  const User({
    required this.id,
    required this.fullName,
    this.email,
    this.phone,
    required this.role,
    this.city,
    this.isActive = true,
    this.createdAt,
  });

  final String id;
  final String fullName;
  final String? email;
  final String? phone;
  final UserRole role;
  final String? city;
  final bool isActive;
  final DateTime? createdAt;

  factory User.fromJson(Map<String, dynamic> json) {
    return User(
      id: (json['id'] ?? '').toString(),
      fullName: (json['full_name'] ?? '').toString(),
      email: json['email']?.toString(),
      phone: json['phone']?.toString(),
      role: UserRole.fromApi(json['role']?.toString()),
      city: json['city']?.toString(),
      isActive: json['is_active'] as bool? ?? true,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'full_name': fullName,
      'email': email,
      'phone': phone,
      'role': role.toApi(),
      'city': city,
      'is_active': isActive,
      'created_at': createdAt?.toIso8601String(),
    };
  }

  User copyWith({
    String? id,
    String? fullName,
    String? email,
    String? phone,
    UserRole? role,
    String? city,
    bool? isActive,
    DateTime? createdAt,
  }) {
    return User(
      id: id ?? this.id,
      fullName: fullName ?? this.fullName,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      role: role ?? this.role,
      city: city ?? this.city,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is User &&
        other.id == id &&
        other.fullName == fullName &&
        other.email == email &&
        other.phone == phone &&
        other.role == role &&
        other.city == city &&
        other.isActive == isActive;
  }

  @override
  int get hashCode =>
      Object.hash(id, fullName, email, phone, role, city, isActive);
}
