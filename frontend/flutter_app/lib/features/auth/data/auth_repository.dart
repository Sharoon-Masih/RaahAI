import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/app_exception.dart';
import '../../../core/network/dio_client.dart';
import 'models/auth_response.dart';
import 'models/user_model.dart';

/// Provider for [AuthRepository] backed by the shared [dioProvider].
final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository(ref.watch(dioProvider));
});

/// Repository wrapping `/auth/*` and `/users/me` endpoints per RaahAI v2 contract.
class AuthRepository {
  AuthRepository(this._dio);

  final Dio _dio;

  /// Self-registers a new APPLICANT account via `POST /auth/register`.
  Future<AuthResponse> register({
    required String fullName,
    String? email,
    String? phone,
    required String password,
    String? city,
  }) async {
    try {
      final payload = <String, dynamic>{
        'full_name': fullName.trim(),
        'password': password,
        if (email != null && email.trim().isNotEmpty) 'email': email.trim(),
        if (phone != null && phone.trim().isNotEmpty) 'phone': phone.trim(),
        if (city != null && city.trim().isNotEmpty) 'city': city.trim(),
      };

      final response = await _dio.post<Map<String, dynamic>>(
        '/auth/register',
        data: payload,
      );
      return AuthResponse.fromJson(_requireMap(response.data));
    } catch (e) {
      throw AppException.from(e);
    }
  }

  /// Signs in with email or phone identifier + password via `POST /auth/login`.
  Future<AuthResponse> login({
    required String identifier,
    required String password,
  }) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/auth/login',
        data: <String, dynamic>{
          'identifier': identifier.trim(),
          'password': password,
        },
      );
      return AuthResponse.fromJson(_requireMap(response.data));
    } catch (e) {
      throw AppException.from(e);
    }
  }

  /// Rotates a refresh token for a fresh access + refresh pair via `POST /auth/refresh`.
  Future<AuthResponse> refresh({required String refreshToken}) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/auth/refresh',
        data: <String, dynamic>{
          'refresh_token': refreshToken,
        },
      );
      return AuthResponse.fromJson(_requireMap(response.data));
    } catch (e) {
      throw AppException.from(e);
    }
  }

  /// Revokes refresh token and optional FCM device token via `POST /auth/logout`.
  Future<void> logout({
    String? refreshToken,
    String? fcmToken,
  }) async {
    try {
      await _dio.post<dynamic>(
        '/auth/logout',
        data: <String, dynamic>{
          if (refreshToken != null && refreshToken.isNotEmpty)
            'refresh_token': refreshToken,
          if (fcmToken != null && fcmToken.isNotEmpty) 'fcm_token': fcmToken,
        },
      );
    } catch (e) {
      throw AppException.from(e);
    }
  }

  /// Fetches the currently authenticated user profile via `GET /users/me`.
  Future<User> getMe() async {
    try {
      final response = await _dio.get<Map<String, dynamic>>('/users/me');
      return User.fromJson(_requireMap(response.data));
    } catch (e) {
      throw AppException.from(e);
    }
  }

  /// Updates editable profile fields for the current user via `PATCH /users/me`.
  Future<User> updateMe({
    String? fullName,
    String? city,
    String? phone,
    String? email,
  }) async {
    try {
      final payload = <String, dynamic>{
        if (fullName != null) 'full_name': fullName.trim(),
        if (city != null) 'city': city.trim(),
        if (phone != null) 'phone': phone.trim(),
        if (email != null) 'email': email.trim(),
      };

      final response = await _dio.patch<Map<String, dynamic>>(
        '/users/me',
        data: payload,
      );
      return User.fromJson(_requireMap(response.data));
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Map<String, dynamic> _requireMap(Map<String, dynamic>? data) {
    if (data == null) {
      throw const UnknownAppException(
        message: 'Empty response received from server.',
        errorCode: 'EMPTY_RESPONSE',
      );
    }
    return data;
  }
}
