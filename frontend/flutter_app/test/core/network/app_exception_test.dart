import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:raahai/core/config/app_config.dart';
import 'package:raahai/core/network/app_exception.dart';
import 'package:raahai/core/network/dio_client.dart';
import 'package:raahai/core/network/safe_debug_log_interceptor.dart';

void main() {
  final dummyRequest = RequestOptions(path: '/applications');

  Response<dynamic> makeResponse(int statusCode, dynamic data) {
    return Response<dynamic>(
      requestOptions: dummyRequest,
      statusCode: statusCode,
      data: data,
    );
  }

  group('AppException Mapping Tests (T2.1)', () {
    test('Maps connectionError and SocketException to NoNetworkException', () {
      final connErr = DioException(
        requestOptions: dummyRequest,
        type: DioExceptionType.connectionError,
      );
      final ex1 = AppException.fromDioException(connErr);
      expect(ex1, isA<NoNetworkException>());
      expect(ex1.errorCode, 'NO_NETWORK');

      final sockErr = DioException(
        requestOptions: dummyRequest,
        type: DioExceptionType.unknown,
        error: const SocketException('Failed host lookup'),
      );
      final ex2 = AppException.fromDioException(sockErr);
      expect(ex2, isA<NoNetworkException>());
    });

    test('Maps connect, send, and receive timeouts to RequestTimeoutException', () {
      for (final type in [
        DioExceptionType.connectionTimeout,
        DioExceptionType.sendTimeout,
        DioExceptionType.receiveTimeout,
      ]) {
        final err = DioException(requestOptions: dummyRequest, type: type);
        final ex = AppException.fromDioException(err);
        expect(ex, isA<RequestTimeoutException>());
        expect(ex.errorCode, 'TIMEOUT');
      }
    });

    test('Maps 401 UNAUTHORIZED from backend envelope', () {
      final err = DioException(
        requestOptions: dummyRequest,
        type: DioExceptionType.badResponse,
        response: makeResponse(401, {
          'success': false,
          'error': 'UNAUTHORIZED',
          'detail': 'Invalid credentials.',
        }),
      );
      final ex = AppException.fromDioException(err);
      expect(ex, isA<UnauthorizedException>());
      expect(ex.statusCode, 401);
      expect(ex.errorCode, 'UNAUTHORIZED');
      expect(ex.message, 'Invalid credentials.');
    });

    test('Maps 403 FORBIDDEN from backend envelope', () {
      final err = DioException(
        requestOptions: dummyRequest,
        type: DioExceptionType.badResponse,
        response: makeResponse(403, {
          'success': false,
          'error': 'FORBIDDEN',
          'detail': "Role 'APPLICANT' is not permitted for this action.",
        }),
      );
      final ex = AppException.fromDioException(err);
      expect(ex, isA<ForbiddenException>());
      expect(ex.statusCode, 403);
      expect(ex.errorCode, 'FORBIDDEN');
      expect(ex.message, contains('not permitted'));
    });

    test('Maps 404 NOT_FOUND from backend envelope', () {
      final err = DioException(
        requestOptions: dummyRequest,
        type: DioExceptionType.badResponse,
        response: makeResponse(404, {
          'success': false,
          'error': 'NOT_FOUND',
          'detail': "Application '00000000-0000-0000-0000-000000000000' not found.",
        }),
      );
      final ex = AppException.fromDioException(err);
      expect(ex, isA<NotFoundException>());
      expect(ex.statusCode, 404);
      expect(ex.errorCode, 'NOT_FOUND');
    });

    test('Maps 409 CONFLICT from backend envelope', () {
      final err = DioException(
        requestOptions: dummyRequest,
        type: DioExceptionType.badResponse,
        response: makeResponse(409, {
          'success': false,
          'error': 'CONFLICT',
          'detail': 'Duplicate application detected within cooldown window.',
        }),
      );
      final ex = AppException.fromDioException(err);
      expect(ex, isA<ConflictException>());
      expect(ex.statusCode, 409);
      expect(ex.errorCode, 'CONFLICT');
    });

    test('Maps 422 FastAPI validation errors with per-field messages', () {
      final err = DioException(
        requestOptions: dummyRequest,
        type: DioExceptionType.badResponse,
        response: makeResponse(422, {
          'detail': [
            {
              'type': 'string_too_short',
              'loc': ['body', 'identifier'],
              'msg': 'String should have at least 3 characters',
            },
            {
              'type': 'missing',
              'loc': ['body', 'password'],
              'msg': 'Field required',
            },
          ],
        }),
      );
      final ex = AppException.fromDioException(err);
      expect(ex, isA<ValidationException>());
      expect(ex.statusCode, 422);
      expect(
        ex.fieldError('identifier'),
        'String should have at least 3 characters',
      );
      expect(ex.fieldError('password'), 'Field required');
      expect(ex.message, contains('identifier: String should have at least 3 characters'));
    });

    test('Maps 5xx responses to ServerException', () {
      for (final code in [500, 502, 503]) {
        final err = DioException(
          requestOptions: dummyRequest,
          type: DioExceptionType.badResponse,
          response: makeResponse(code, {
            'success': false,
            'error': 'INTERNAL_SERVER_ERROR',
            'detail': 'Database unavailable',
          }),
        );
        final ex = AppException.fromDioException(err);
        expect(ex, isA<ServerException>());
        expect(ex.statusCode, code);
        expect(ex.message, 'Database unavailable');
      }
    });

    test('Maps unknown errors and non-Dio exceptions to UnknownAppException', () {
      final err = DioException(
        requestOptions: dummyRequest,
        type: DioExceptionType.unknown,
        error: StateError('unexpected'),
      );
      expect(AppException.fromDioException(err), isA<UnknownAppException>());
      expect(AppException.from(const FormatException('bad')), isA<UnknownAppException>());
    });
  });

  group('Dio Client & SafeDebugLogInterceptor Tests (T2.1)', () {
    test('Configures single Dio baseUrl, 15s timeouts, and JSON headers', () {
      final dio = createDioClient();
      expect(dio.options.baseUrl, AppConfig.fullApiUrl);
      expect(dio.options.connectTimeout, const Duration(seconds: 15));
      expect(dio.options.receiveTimeout, const Duration(seconds: 15));
      expect(dio.options.headers['Content-Type'], 'application/json');
      expect(dio.options.headers['Accept'], 'application/json');
    });

    test('SafeDebugLogInterceptor redacts tokens and passwords', () {
      final redactedHeaders = SafeDebugLogInterceptor.sanitizeHeaders({
        'Authorization': 'Bearer super_secret_jwt',
        'Content-Type': 'application/json',
      });
      expect(redactedHeaders['Authorization'], '***REDACTED***');
      expect(redactedHeaders['Content-Type'], 'application/json');

      final redactedBody = SafeDebugLogInterceptor.sanitizePayload({
        'identifier': 'admin@raahai.org',
        'password': 'Admin@123',
        'tokens': {
          'access_token': 'jwt_a',
          'refresh_token': 'jwt_r',
        },
        'fcm_token': 'fcm_123',
      }) as Map<String, dynamic>;

      expect(redactedBody['identifier'], 'admin@raahai.org');
      expect(redactedBody['password'], '***REDACTED***');
      expect(redactedBody['fcm_token'], '***REDACTED***');
      final tokens = redactedBody['tokens'] as Map<String, dynamic>;
      expect(tokens['access_token'], '***REDACTED***');
      expect(tokens['refresh_token'], '***REDACTED***');
    });
  });
}
