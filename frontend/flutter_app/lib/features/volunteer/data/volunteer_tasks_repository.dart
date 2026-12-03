import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/app_exception.dart';
import '../../../core/network/dio_client.dart';
import 'models/volunteer_task_models.dart';

/// Provides [VolunteerTasksRepository] backed by authenticated [dioProvider].
final volunteerTasksRepositoryProvider =
    Provider<VolunteerTasksRepository>((ref) {
  return VolunteerTasksRepository(ref.watch(dioProvider));
});

/// Repository managing field assignments and execution for authenticated volunteers.
class VolunteerTasksRepository {
  VolunteerTasksRepository(this._dio);

  final Dio _dio;

  /// `GET /volunteer/tasks` — List tasks assigned to the current volunteer.
  Future<VolunteerTaskListPage> listMyTasks({
    VolunteerTaskListFilter filter = const VolunteerTaskListFilter(),
  }) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/volunteer/tasks',
        queryParameters: filter.toQueryParameters(),
      );
      return VolunteerTaskListPage.fromJson(response.data ?? const {});
    } catch (e) {
      throw AppException.from(e);
    }
  }

  /// `GET /volunteer/tasks/{dispatch_id}` — View task details, instructions, and contacts.
  Future<VolunteerTask> getTaskDetail(String dispatchId) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/volunteer/tasks/$dispatchId',
      );
      return VolunteerTask.fromJson(response.data ?? const {});
    } catch (e) {
      throw AppException.from(e);
    }
  }

  /// `POST /volunteer/tasks/{dispatch_id}/start` — Mark assigned task as IN_PROGRESS.
  Future<VolunteerTask> startTask(String dispatchId) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/volunteer/tasks/$dispatchId/start',
      );
      return VolunteerTask.fromJson(response.data ?? const {});
    } catch (e) {
      throw AppException.from(e);
    }
  }

  /// `POST /volunteer/tasks/{dispatch_id}/submit-completion` — Submit delivery note and proof for verification.
  Future<VolunteerTask> submitCompletion({
    required String dispatchId,
    required SubmitCompletionInput input,
  }) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/volunteer/tasks/$dispatchId/submit-completion',
        data: input.toJson(),
      );
      return VolunteerTask.fromJson(response.data ?? const {});
    } catch (e) {
      throw AppException.from(e);
    }
  }
}
