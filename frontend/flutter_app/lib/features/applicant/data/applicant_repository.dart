import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/app_exception.dart';
import '../../../core/network/dio_client.dart';
import 'models/application_enums.dart';
import 'models/application_models.dart';

/// Provider for [ApplicantRepository] backed by shared [dioProvider].
final applicantRepositoryProvider = Provider<ApplicantRepository>((ref) {
  return ApplicantRepository(ref.watch(dioProvider));
});

/// Repository wrapping `/applications/*` endpoints for the Applicant role.
class ApplicantRepository {
  ApplicantRepository(this._dio);

  final Dio _dio;

  /// Submits a new help request (free text or structured form) via `POST /applications`.
  Future<SubmitApplicationResult> submitApplication(
    SubmitApplicationInput input,
  ) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/applications',
        data: input.toJson(),
      );
      return SubmitApplicationResult.fromJson(
        response.data ?? const <String, dynamic>{},
      );
    } catch (e) {
      throw AppException.from(e);
    }
  }

  /// Submits an unauthenticated help request via `POST /public/applications`.
  Future<SubmitApplicationResult> submitPublicApplication(
    SubmitApplicationInput input,
  ) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/public/applications',
        data: input.toJson(),
      );
      return SubmitApplicationResult.fromJson(
        response.data ?? const <String, dynamic>{},
      );
    } catch (e) {
      throw AppException.from(e);
    }
  }

  /// Fetches paginated applicant cases via `GET /applications/my`.
  Future<ApplicationListPage> listMyApplications({
    WorkflowStatus? workflowStatus,
    CrisisType? crisisType,
    int page = 1,
    int limit = 20,
  }) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/applications/my',
        queryParameters: <String, dynamic>{
          if (workflowStatus != null) 'workflow_status': workflowStatus.toApi(),
          if (crisisType != null) 'crisis_type': crisisType.toApi(),
          'page': page,
          'limit': limit,
        },
      );
      return ApplicationListPage.fromJson(
        response.data ?? const <String, dynamic>{},
      );
    } catch (e) {
      throw AppException.from(e);
    }
  }

  /// Fetches full case details, status timeline, AI summary, and dispatch info
  /// via `GET /applications/{id}`.
  Future<ApplicationDetail> getApplicationDetail(String applicationId) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/applications/$applicationId',
      );
      return ApplicationDetail.fromJson(
        response.data ?? const <String, dynamic>{},
      );
    } catch (e) {
      throw AppException.from(e);
    }
  }

  /// Edits and resubmits an `OBJECTION_RAISED` case via `PATCH /applications/{id}/resubmit`.
  Future<SubmitApplicationResult> resubmitApplication(
    String applicationId,
    ResubmitApplicationInput input,
  ) async {
    try {
      final response = await _dio.patch<Map<String, dynamic>>(
        '/applications/$applicationId/resubmit',
        data: input.toJson(),
      );
      return SubmitApplicationResult.fromJson(
        response.data ?? const <String, dynamic>{},
      );
    } catch (e) {
      throw AppException.from(e);
    }
  }
}
