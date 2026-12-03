import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:raahai/core/network/app_exception.dart';
import 'package:raahai/core/network/dio_client.dart';
import 'package:raahai/features/reception/data/models/volunteer_models.dart';

/// Provides [VolunteersRepository] backed by the shared [dioProvider].
final volunteersRepositoryProvider = Provider<VolunteersRepository>((ref) {
  return VolunteersRepository(ref.watch(dioProvider));
});

/// Repository for all `/volunteers*` endpoints.
class VolunteersRepository {
  VolunteersRepository(this._dio);

  final Dio _dio;

  /// `POST /volunteers` — create a new volunteer.
  Future<Volunteer> createVolunteer(CreateVolunteerInput input) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/volunteers',
        data: input.toJson(),
      );
      return Volunteer.fromJson(response.data ?? const {});
    } catch (e) {
      throw AppException.from(e);
    }
  }

  /// `GET /volunteers` — paginated volunteer directory with optional filters.
  Future<VolunteerListPage> listVolunteers({
    String? city,
    bool? available,
    String? search,
    int page = 1,
    int limit = 20,
  }) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/volunteers',
        queryParameters: {
          if (city != null && city.trim().isNotEmpty) 'city': city.trim(),
          if (available != null) 'available': available,
          if (search != null && search.trim().isNotEmpty)
            'search': search.trim(),
          'page': page,
          'limit': limit,
        },
      );
      return VolunteerListPage.fromJson(response.data ?? const {});
    } catch (e) {
      throw AppException.from(e);
    }
  }

  /// `GET /volunteers/{volunteer_id}` — fetch single volunteer.
  Future<Volunteer> getVolunteer(String volunteerId) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/volunteers/$volunteerId',
      );
      return Volunteer.fromJson(response.data ?? const {});
    } catch (e) {
      throw AppException.from(e);
    }
  }

  /// `POST /volunteers/{volunteer_id}/account` — provision VOLUNTEER login.
  Future<Volunteer> createVolunteerAccount(
    String volunteerId,
    CreateVolunteerAccountInput input,
  ) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/volunteers/$volunteerId/account',
        data: input.toJson(),
      );
      return Volunteer.fromJson(response.data ?? const {});
    } catch (e) {
      throw AppException.from(e);
    }
  }

  /// `PATCH /volunteers/{volunteer_id}` — update profile or availability.
  Future<Volunteer> updateVolunteer(
    String volunteerId,
    UpdateVolunteerInput input,
  ) async {
    try {
      final response = await _dio.patch<Map<String, dynamic>>(
        '/volunteers/$volunteerId',
        data: input.toJson(),
      );
      return Volunteer.fromJson(response.data ?? const {});
    } catch (e) {
      throw AppException.from(e);
    }
  }

  /// `DELETE /volunteers/{volunteer_id}` — deactivate volunteer without active cases.
  Future<Map<String, dynamic>> deleteVolunteer(String volunteerId) async {
    try {
      final response = await _dio.delete<Map<String, dynamic>>(
        '/volunteers/$volunteerId',
      );
      return response.data ?? const {};
    } catch (e) {
      throw AppException.from(e);
    }
  }
}
