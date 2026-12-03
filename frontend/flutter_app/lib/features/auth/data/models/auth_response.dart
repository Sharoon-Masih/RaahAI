import 'package:flutter/foundation.dart';

import 'user_model.dart';

/// Response envelope returned by `/auth/register`, `/auth/login`, and `/auth/refresh`.
@immutable
class AuthResponse {
  const AuthResponse({
    required this.accessToken,
    required this.refreshToken,
    this.tokenType = 'bearer',
    required this.expiresInMinutes,
    required this.user,
  });

  final String accessToken;
  final String refreshToken;
  final String tokenType;
  final int expiresInMinutes;
  final User user;

  factory AuthResponse.fromJson(Map<String, dynamic> json) {
    final userMap = json['user'];
    if (userMap is! Map<String, dynamic>) {
      throw const FormatException('Missing user object in AuthResponse');
    }

    return AuthResponse(
      accessToken: (json['access_token'] ?? '').toString(),
      refreshToken: (json['refresh_token'] ?? '').toString(),
      tokenType: (json['token_type'] ?? 'bearer').toString(),
      expiresInMinutes: (json['expires_in_minutes'] as num?)?.toInt() ?? 60,
      user: User.fromJson(userMap),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'access_token': accessToken,
      'refresh_token': refreshToken,
      'token_type': tokenType,
      'expires_in_minutes': expiresInMinutes,
      'user': user.toJson(),
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AuthResponse &&
        other.accessToken == accessToken &&
        other.refreshToken == refreshToken &&
        other.tokenType == tokenType &&
        other.expiresInMinutes == expiresInMinutes &&
        other.user == user;
  }

  @override
  int get hashCode =>
      Object.hash(accessToken, refreshToken, tokenType, expiresInMinutes, user);
}
