import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/app_config.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/dio_client.dart';

/// Outcome of attempting to upload a delivery proof image.
@immutable
class ProofUploadResult {
  const ProofUploadResult({
    this.proofUrl,
    this.requiresManualUrlFallback = false,
    this.noticeMessage,
  });

  final String? proofUrl;
  final bool requiresManualUrlFallback;
  final String? noticeMessage;
}

/// Service that uploads a volunteer's delivery proof photo and returns a `proof_url`
/// string expected by `POST /volunteer/tasks/{dispatch_id}/submit-completion`.
///
/// Uses `--dart-define=PROOF_UPLOAD_ENDPOINT=...` when provided, otherwise uploads
/// directly to `POST /volunteer/tasks/{dispatch_id}/upload-proof` when [dispatchId]
/// is supplied, falling back to manual URL entry only if no endpoint is available.
abstract class ProofUploadService {
  Future<ProofUploadResult> uploadProofImage({
    String? dispatchId,
    required Uint8List bytes,
    required String filename,
    required void Function(double progress) onProgress,
  });
}

class DefaultProofUploadService implements ProofUploadService {
  DefaultProofUploadService(this._dio);

  final Dio _dio;

  static DioMediaType _mediaTypeForFilename(String filename) {
    final lower = filename.toLowerCase().trim();
    if (lower.endsWith('.png')) return DioMediaType('image', 'png');
    if (lower.endsWith('.webp')) return DioMediaType('image', 'webp');
    return DioMediaType('image', 'jpeg');
  }

  @override
  Future<ProofUploadResult> uploadProofImage({
    String? dispatchId,
    required Uint8List bytes,
    required String filename,
    required void Function(double progress) onProgress,
  }) async {
    final overrideEndpoint = AppConfig.proofUploadEndpoint.trim();
    final endpoint = overrideEndpoint.isNotEmpty
        ? overrideEndpoint
        : (dispatchId != null && dispatchId.trim().isNotEmpty
            ? '/volunteer/tasks/${dispatchId.trim()}/upload-proof'
            : '');

    if (endpoint.isEmpty) {
      onProgress(1.0);
      return const ProofUploadResult(
        requiresManualUrlFallback: true,
        noticeMessage:
            'Photo preview attached locally. No server upload endpoint is configured yet — paste an image URL below or submit with your delivery note.',
      );
    }

    try {
      final safeName = filename.trim().isEmpty ? 'proof.jpg' : filename.trim();
      final formData = FormData.fromMap(<String, dynamic>{
        'file': MultipartFile.fromBytes(
          bytes,
          filename: safeName,
          contentType: _mediaTypeForFilename(safeName),
        ),
      });

      final response = await _dio.post<Map<String, dynamic>>(
        endpoint,
        data: formData,
        onSendProgress: (sent, total) {
          if (total > 0) {
            onProgress((sent / total).clamp(0.0, 1.0));
          }
        },
      );

      final body = response.data ?? const <String, dynamic>{};
      final dataMap = body['data'] as Map<String, dynamic>?;
      final url = (body['proof_url'] ??
              body['url'] ??
              dataMap?['proof_url'] ??
              dataMap?['url'])
          ?.toString();

      if (url == null || url.trim().isEmpty) {
        return const ProofUploadResult(
          requiresManualUrlFallback: true,
          noticeMessage:
              'Upload completed without returning a proof URL. Please paste the hosted URL below.',
        );
      }

      onProgress(1.0);
      return ProofUploadResult(proofUrl: url.trim());
    } catch (e) {
      throw AppException.from(e);
    }
  }
}

/// Provides [ProofUploadService] backed by authenticated [dioProvider].
final proofUploadServiceProvider = Provider<ProofUploadService>((ref) {
  return DefaultProofUploadService(ref.watch(dioProvider));
});
