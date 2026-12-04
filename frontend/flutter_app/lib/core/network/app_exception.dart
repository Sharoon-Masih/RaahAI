import 'package:dio/dio.dart';

/// Base typed exception for all network and API failures across RaahAI.
/// Screens display these via shared [ErrorState] or [AppSnackbar], never raw exceptions.
sealed class AppException implements Exception {
  const AppException({
    required this.message,
    this.statusCode,
    this.errorCode,
    this.fieldErrors = const {},
  });

  final String message;
  final int? statusCode;
  final String? errorCode;
  final Map<String, String> fieldErrors;

  /// Returns a field-specific validation error if present (primarily for 422).
  String? fieldError(String fieldName) => fieldErrors[fieldName];

  /// Maps any caught object (DioException, AppException, etc.) to [AppException].
  factory AppException.from(Object error) {
    if (error is AppException) return error;
    if (error is DioException) return AppException.fromDioException(error);
    return const UnknownAppException(
      message: 'An unexpected error occurred. Please try again.',
      errorCode: 'UNKNOWN',
    );
  }

  /// Maps a [DioException] to the exact typed [AppException] subclass.
  factory AppException.fromDioException(DioException err) {
    // Check if an inner AppException was already attached
    if (err.error is AppException) {
      return err.error! as AppException;
    }

    switch (err.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return const RequestTimeoutException(
          message: 'The request timed out. Please check your connection and try again.',
          errorCode: 'TIMEOUT',
        );

      case DioExceptionType.connectionError:
        return const NoNetworkException(
          message: 'Unable to reach the server. Please check your internet connection.',
          errorCode: 'NO_NETWORK',
        );

      case DioExceptionType.cancel:
        return const UnknownAppException(
          message: 'Request was cancelled.',
          errorCode: 'CANCELLED',
        );

      case DioExceptionType.badCertificate:
        return const NoNetworkException(
          message: 'Secure connection to the server could not be verified.',
          errorCode: 'BAD_CERTIFICATE',
        );

      case DioExceptionType.unknown:
        final errorText = err.error?.toString() ?? '';
        if (errorText.contains('SocketException') ||
            errorText.contains('Failed host lookup') ||
            errorText.contains('XMLHttpRequest error')) {
          return const NoNetworkException(
            message: 'No internet connection detected. Please check your network.',
            errorCode: 'NO_NETWORK',
          );
        }
        return const UnknownAppException(
          message: 'A network error occurred. Please try again.',
          errorCode: 'UNKNOWN',
        );

      case DioExceptionType.badResponse:
        return _mapStatusCodeResponse(
          statusCode: err.response?.statusCode,
          data: err.response?.data,
        );
    }
  }

  static AppException _mapStatusCodeResponse({
    required int? statusCode,
    required dynamic data,
  }) {
    final parsed = _parseErrorPayload(data);
    final detail = parsed.message;
    final errorCode = parsed.errorCode;

    if (statusCode == null) {
      return UnknownAppException(
        message: detail ?? 'An unknown server error occurred.',
        errorCode: errorCode ?? 'UNKNOWN',
      );
    }

    switch (statusCode) {
      case 400:
        return BadRequestException(
          message: detail ?? 'Invalid request. Please check your inputs.',
          statusCode: statusCode,
          errorCode: errorCode ?? 'BAD_REQUEST',
        );
      case 401:
        return UnauthorizedException(
          message: detail ?? 'Invalid credentials or session expired.',
          statusCode: statusCode,
          errorCode: errorCode ?? 'UNAUTHORIZED',
        );
      case 403:
        return ForbiddenException(
          message: detail ?? 'You do not have permission to perform this action.',
          statusCode: statusCode,
          errorCode: errorCode ?? 'FORBIDDEN',
        );
      case 404:
        return NotFoundException(
          message: detail ?? 'The requested resource was not found.',
          statusCode: statusCode,
          errorCode: errorCode ?? 'NOT_FOUND',
        );
      case 409:
        return ConflictException(
          message: detail ?? 'A conflict occurred with the current resource state.',
          statusCode: statusCode,
          errorCode: errorCode ?? 'CONFLICT',
        );
      case 422:
        return ValidationException(
          message: detail ?? 'Please review the highlighted form fields.',
          statusCode: statusCode,
          errorCode: errorCode ?? 'VALIDATION_ERROR',
          fieldErrors: parsed.fieldErrors,
        );
      default:
        if (statusCode >= 500 && statusCode < 600) {
          return ServerException(
            message: detail ?? 'Server error ($statusCode). Please try again shortly.',
            statusCode: statusCode,
            errorCode: errorCode ?? 'SERVER_ERROR',
          );
        }
        return UnknownAppException(
          message: detail ?? 'Unexpected HTTP error ($statusCode).',
          statusCode: statusCode,
          errorCode: errorCode ?? 'HTTP_$statusCode',
        );
    }
  }

  static _ParsedErrorPayload _parseErrorPayload(dynamic data) {
    if (data is! Map) {
      if (data is String && data.trim().isNotEmpty) {
        return _ParsedErrorPayload(message: data.trim());
      }
      return const _ParsedErrorPayload();
    }

    final errorCode = data['error']?.toString();
    final rawDetail = data['detail'];

    // FastAPI 422 validation list format:
    // "detail": [{"loc": ["body", "field"], "msg": "...", "type": "..."}]
    if (rawDetail is List) {
      final fieldErrors = <String, String>{};
      final messages = <String>[];

      for (final item in rawDetail) {
        if (item is Map) {
          final msg = item['msg']?.toString().trim();
          final loc = item['loc'];
          String? fieldName;
          if (loc is List && loc.isNotEmpty) {
            fieldName = loc.last.toString();
          }

          if (msg != null && msg.isNotEmpty) {
            if (fieldName != null &&
                fieldName.isNotEmpty &&
                fieldName != 'body') {
              fieldErrors[fieldName] = msg;
              messages.add('$fieldName: $msg');
            } else {
              messages.add(msg);
            }
          }
        }
      }

      return _ParsedErrorPayload(
        errorCode: errorCode,
        message: messages.isNotEmpty
            ? messages.join('\n')
            : 'Validation failed. Please check your input.',
        fieldErrors: fieldErrors,
      );
    }

    // Standard RaahAI AppError format:
    // {"success": false, "error": "UNAUTHORIZED", "detail": "Invalid credentials."}
    if (rawDetail != null && rawDetail.toString().trim().isNotEmpty) {
      return _ParsedErrorPayload(
        errorCode: errorCode,
        message: rawDetail.toString().trim(),
      );
    }

    final fallbackMessage = data['message']?.toString().trim();
    return _ParsedErrorPayload(
      errorCode: errorCode,
      message: (fallbackMessage != null && fallbackMessage.isNotEmpty)
          ? fallbackMessage
          : null,
    );
  }

  @override
  String toString() =>
      '$runtimeType(statusCode: $statusCode, errorCode: $errorCode, message: $message)';
}

class _ParsedErrorPayload {
  const _ParsedErrorPayload({
    this.message,
    this.errorCode,
    this.fieldErrors = const {},
  });

  final String? message;
  final String? errorCode;
  final Map<String, String> fieldErrors;
}

final class NoNetworkException extends AppException {
  const NoNetworkException({
    required super.message,
    super.errorCode,
  });
}

final class RequestTimeoutException extends AppException {
  const RequestTimeoutException({
    required super.message,
    super.errorCode,
  });
}

final class BadRequestException extends AppException {
  const BadRequestException({
    required super.message,
    super.statusCode,
    super.errorCode,
  });
}

final class UnauthorizedException extends AppException {
  const UnauthorizedException({
    required super.message,
    super.statusCode,
    super.errorCode,
  });
}

final class ForbiddenException extends AppException {
  const ForbiddenException({
    required super.message,
    super.statusCode,
    super.errorCode,
  });
}

final class NotFoundException extends AppException {
  const NotFoundException({
    required super.message,
    super.statusCode,
    super.errorCode,
  });
}

final class ConflictException extends AppException {
  const ConflictException({
    required super.message,
    super.statusCode,
    super.errorCode,
  });
}

final class ValidationException extends AppException {
  const ValidationException({
    required super.message,
    super.statusCode,
    super.errorCode,
    super.fieldErrors,
  });
}

final class ServerException extends AppException {
  const ServerException({
    required super.message,
    super.statusCode,
    super.errorCode,
  });
}

final class UnknownAppException extends AppException {
  const UnknownAppException({
    required super.message,
    super.statusCode,
    super.errorCode,
  });
}
