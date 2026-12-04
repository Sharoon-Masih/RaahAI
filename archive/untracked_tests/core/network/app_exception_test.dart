// test/core/network/app_exception_test.dart

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_app/core/network/app_exception.dart';

void main() {
  group('AppException.fromDioException Mapping', () {
    final defaultReqOptions = RequestOptions(path: '/test');

    test('maps connectionTimeout to TimeoutException', () {
      final dioException = DioException(
        requestOptions: defaultReqOptions,
        type: DioExceptionType.connectionTimeout,
      );

      final appException = AppException.fromDioException(dioException);
      expect(appException, isA<TimeoutException>());
      expect(appException.userMessage, contains('timed out'));
    });

    test('maps connectionError to NoNetworkException', () {
      final dioException = DioException(
        requestOptions: defaultReqOptions,
        type: DioExceptionType.connectionError,
      );

      final appException = AppException.fromDioException(dioException);
      expect(appException, isA<NoNetworkException>());
      expect(appException.userMessage, contains('connect to RaahAI server'));
    });

    test('maps 400 Bad Request to BadRequestException', () {
      final dioException = DioException(
        requestOptions: defaultReqOptions,
        type: DioExceptionType.badResponse,
        response: Response(
          requestOptions: defaultReqOptions,
          statusCode: 400,
          data: {'detail': 'Invalid parameters provided'},
        ),
      );

      final appException = AppException.fromDioException(dioException);
      expect(appException, isA<BadRequestException>());
      expect(appException.statusCode, 400);
      expect(appException.userMessage, 'Invalid parameters provided');
    });

    test('maps 401 Unauthorized to UnauthorizedException', () {
      final dioException = DioException(
        requestOptions: defaultReqOptions,
        type: DioExceptionType.badResponse,
        response: Response(
          requestOptions: defaultReqOptions,
          statusCode: 401,
          data: {'detail': 'Invalid email or password'},
        ),
      );

      final appException = AppException.fromDioException(dioException);
      expect(appException, isA<UnauthorizedException>());
      expect(appException.statusCode, 401);
      expect(appException.userMessage, 'Invalid email or password');
    });

    test('maps 403 Forbidden to ForbiddenException', () {
      final dioException = DioException(
        requestOptions: defaultReqOptions,
        type: DioExceptionType.badResponse,
        response: Response(
          requestOptions: defaultReqOptions,
          statusCode: 403,
          data: {'detail': 'Admin permission required'},
        ),
      );

      final appException = AppException.fromDioException(dioException);
      expect(appException, isA<ForbiddenException>());
      expect(appException.statusCode, 403);
      expect(appException.userMessage, 'Admin permission required');
    });

    test('maps 404 Not Found to NotFoundException', () {
      final dioException = DioException(
        requestOptions: defaultReqOptions,
        type: DioExceptionType.badResponse,
        response: Response(
          requestOptions: defaultReqOptions,
          statusCode: 404,
          data: {'detail': 'Application not found'},
        ),
      );

      final appException = AppException.fromDioException(dioException);
      expect(appException, isA<NotFoundException>());
      expect(appException.statusCode, 404);
      expect(appException.userMessage, 'Application not found');
    });

    test('maps 409 Conflict to ConflictException', () {
      final dioException = DioException(
        requestOptions: defaultReqOptions,
        type: DioExceptionType.badResponse,
        response: Response(
          requestOptions: defaultReqOptions,
          statusCode: 409,
          data: {'detail': 'Phone number is already registered'},
        ),
      );

      final appException = AppException.fromDioException(dioException);
      expect(appException, isA<ConflictException>());
      expect(appException.statusCode, 409);
      expect(appException.userMessage, 'Phone number is already registered');
    });

    test('maps 422 FastAPI validation error to ValidationException with fieldErrors', () {
      final dioException = DioException(
        requestOptions: defaultReqOptions,
        type: DioExceptionType.badResponse,
        response: Response(
          requestOptions: defaultReqOptions,
          statusCode: 422,
          data: {
            'detail': [
              {
                'loc': ['body', 'phone'],
                'msg': 'Field required',
                'type': 'missing',
              },
              {
                'loc': ['body', 'crisis_type'],
                'msg': 'Input should be food, medical, education, emergency_cash or flood_relief',
                'type': 'enum',
              },
            ],
          },
        ),
      );

      final appException = AppException.fromDioException(dioException);
      expect(appException, isA<ValidationException>());
      final valEx = appException as ValidationException;
      expect(valEx.statusCode, 422);
      expect(valEx.getFieldError('phone'), 'Field required');
      expect(
        valEx.getFieldError('crisis_type'),
        contains('Input should be food'),
      );
    });

    test('maps 500 Internal Server Error to ServerException', () {
      final dioException = DioException(
        requestOptions: defaultReqOptions,
        type: DioExceptionType.badResponse,
        response: Response(
          requestOptions: defaultReqOptions,
          statusCode: 500,
          data: {'detail': 'Internal Server Error'},
        ),
      );

      final appException = AppException.fromDioException(dioException);
      expect(appException, isA<ServerException>());
      expect(appException.statusCode, 500);
      expect(appException.userMessage, contains('Server error encountered'));
    });
  });
}
