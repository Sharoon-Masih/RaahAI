import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

/// Debug-only HTTP logger that NEVER prints tokens, passwords, or auth headers.
class SafeDebugLogInterceptor extends Interceptor {
  SafeDebugLogInterceptor({
    void Function(String line)? printer,
  }) : _printer = printer ?? debugPrint;

  final void Function(String line) _printer;

  static const Set<String> _sensitiveKeys = {
    'authorization',
    'access_token',
    'refresh_token',
    'fcm_token',
    'password',
    'token',
    'cookie',
    'set-cookie',
  };

  /// Redacts sensitive headers before logging.
  static Map<String, dynamic> sanitizeHeaders(Map<String, dynamic> headers) {
    final sanitized = <String, dynamic>{};
    for (final entry in headers.entries) {
      final keyLower = entry.key.toLowerCase();
      if (_sensitiveKeys.contains(keyLower)) {
        sanitized[entry.key] = '***REDACTED***';
      } else {
        sanitized[entry.key] = entry.value;
      }
    }
    return sanitized;
  }

  /// Recursively redacts sensitive keys from JSON Maps and Lists before logging.
  static dynamic sanitizePayload(dynamic data) {
    if (data is Map) {
      final result = <String, dynamic>{};
      for (final entry in data.entries) {
        final keyStr = entry.key.toString();
        if (_sensitiveKeys.contains(keyStr.toLowerCase())) {
          result[keyStr] = '***REDACTED***';
        } else {
          result[keyStr] = sanitizePayload(entry.value);
        }
      }
      return result;
    }
    if (data is List) {
      return data.map(sanitizePayload).toList();
    }
    return data;
  }

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (kDebugMode) {
      _printer('--> ${options.method} ${options.uri}');
      if (options.queryParameters.isNotEmpty) {
        _printer('    query: ${sanitizePayload(options.queryParameters)}');
      }
      if (options.data != null) {
        _printer('    body: ${sanitizePayload(options.data)}');
      }
    }
    handler.next(options);
  }

  @override
  void onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) {
    if (kDebugMode) {
      _printer(
        '<-- ${response.statusCode} ${response.requestOptions.method} ${response.requestOptions.uri}',
      );
    }
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    if (kDebugMode) {
      _printer(
        '<-- ERROR ${err.response?.statusCode ?? err.type.name} ${err.requestOptions.method} ${err.requestOptions.uri}',
      );
    }
    handler.next(err);
  }
}
