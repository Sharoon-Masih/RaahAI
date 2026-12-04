import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:raahai/core/network/app_exception.dart';
import 'package:raahai/core/network/dio_client.dart';
import 'package:raahai/features/applicant/data/models/application_models.dart';
import 'package:raahai/features/reception/data/models/reception_models.dart';

/// Provides [ReceptionRepository] backed by the shared [dioProvider].
final receptionRepositoryProvider = Provider<ReceptionRepository>((ref) {
  return ReceptionRepository(ref.watch(dioProvider));
});

/// Repository for all `/reception/applications*` endpoints.
class ReceptionRepository {
  ReceptionRepository(this._dio);

  final Dio _dio;

  /// `GET /reception/applications` — paginated, filtered case queue.
  Future<ApplicationListPage> listQueue({
    ReceptionQueueFilter filter = const ReceptionQueueFilter(),
  }) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/reception/applications',
        queryParameters: filter.toQueryParameters(),
      );
      return ApplicationListPage.fromJson(response.data ?? const {});
    } catch (e) {
      throw AppException.from(e);
    }
  }

  /// `POST /reception/applications` — walk-in/phone submission on behalf of applicant.
  Future<SubmitApplicationResult> createWalkIn(
    SubmitApplicationInput input,
  ) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/reception/applications',
        data: input.toJson(),
      );
      return SubmitApplicationResult.fromJson(response.data ?? const {});
    } catch (e) {
      throw AppException.from(e);
    }
  }

  /// `GET /reception/applications/{application_id}` — full detail, AI & traces.
  Future<ReceptionCaseDetail> getDetail(String applicationId) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/reception/applications/$applicationId',
      );
      return ReceptionCaseDetail.fromJson(response.data ?? const {});
    } catch (e) {
      throw AppException.from(e);
    }
  }

  /// `PATCH /reception/applications/{application_id}/resubmit` — reception edit & resubmit.
  Future<SubmitApplicationResult> resubmitWalkIn(
    String applicationId,
    ResubmitApplicationInput input,
  ) async {
    try {
      final response = await _dio.patch<Map<String, dynamic>>(
        '/reception/applications/$applicationId/resubmit',
        data: input.toJson(),
      );
      return SubmitApplicationResult.fromJson(response.data ?? const {});
    } catch (e) {
      throw AppException.from(e);
    }
  }

  /// `POST /reception/applications/{application_id}/approve`.
  Future<ReceptionCaseDetail> approve(
    String applicationId, {
    ApproveApplicationInput input = const ApproveApplicationInput(),
  }) async {
    return _postCaseAction(
      '/reception/applications/$applicationId/approve',
      data: input.toJson(),
    );
  }

  /// `POST /reception/applications/{application_id}/assign-volunteer`.
  Future<ReceptionCaseDetail> assignVolunteer(
    String applicationId,
    AssignVolunteerInput input,
  ) async {
    return _postCaseAction(
      '/reception/applications/$applicationId/assign-volunteer',
      data: input.toJson(),
    );
  }

  /// `POST /reception/applications/{application_id}/raise-objection`.
  Future<ReceptionCaseDetail> raiseObjection(
    String applicationId,
    RaiseObjectionInput input,
  ) async {
    return _postCaseAction(
      '/reception/applications/$applicationId/raise-objection',
      data: input.toJson(),
    );
  }

  /// `POST /reception/applications/{application_id}/reject`.
  Future<ReceptionCaseDetail> reject(
    String applicationId,
    RejectApplicationInput input,
  ) async {
    return _postCaseAction(
      '/reception/applications/$applicationId/reject',
      data: input.toJson(),
    );
  }

  /// `POST /reception/applications/{application_id}/complete`.
  Future<ReceptionCaseDetail> complete(
    String applicationId, {
    CompleteApplicationInput input = const CompleteApplicationInput(),
  }) async {
    return _postCaseAction(
      '/reception/applications/$applicationId/complete',
      data: input.toJson(),
    );
  }

  /// `POST /reception/applications/{application_id}/reopen-task`.
  Future<ReceptionCaseDetail> reopenTask(
    String applicationId,
    ReopenTaskInput input,
  ) async {
    return _postCaseAction(
      '/reception/applications/$applicationId/reopen-task',
      data: input.toJson(),
    );
  }

  /// `POST /reception/applications/{application_id}/requeue-ai`.
  Future<Map<String, dynamic>> requeueAi(String applicationId) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/reception/applications/$applicationId/requeue-ai',
      );
      return response.data ?? const {};
    } catch (e) {
      throw AppException.from(e);
    }
  }

  /// `POST /reception/bulk-upload` — imports CSV or XLSX applications spreadsheet.
  Future<BulkUploadResult> bulkUpload({
    required Uint8List bytes,
    required String filename,
  }) async {
    final safeName = filename.trim().isEmpty ? 'bulk_import.csv' : filename.trim();
    final isXlsx = safeName.toLowerCase().endsWith('.xlsx');
    final mediaType = isXlsx
        ? DioMediaType(
            'application',
            'vnd.openxmlformats-officedocument.spreadsheetml.sheet',
          )
        : DioMediaType('text', 'csv');

    try {
      final formData = FormData.fromMap(<String, dynamic>{
        'file': MultipartFile.fromBytes(
          bytes,
          filename: safeName,
          contentType: mediaType,
        ),
      });
      final response = await _dio.post<Map<String, dynamic>>(
        '/reception/bulk-upload',
        data: formData,
      );
      return BulkUploadResult.fromJson(response.data ?? const {});
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<ReceptionCaseDetail> _postCaseAction(
    String path, {
    required Map<String, dynamic> data,
  }) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(path, data: data);
      return ReceptionCaseDetail.fromJson(response.data ?? const {});
    } catch (e) {
      throw AppException.from(e);
    }
  }
}
