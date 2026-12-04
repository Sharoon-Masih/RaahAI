import 'dart:async';

import 'package:dio/dio.dart';

import '../storage/token_storage.dart';

/// Callback triggered when token refresh fails and the user must re-authenticate.
typedef SessionExpiredCallback = Future<void> Function(String message);

/// Interceptor that attaches `Authorization: Bearer <access_token>` to
/// authenticated requests and performs single-flight silent token rotation
/// on 401 responses via `POST /auth/refresh`.
class AuthInterceptor extends Interceptor {
  AuthInterceptor({
    required TokenStorage tokenStorage,
    required Dio dio,
    Dio? refreshDio,
    SessionExpiredCallback? onSessionExpired,
    FutureOr<void> Function(Map<String, dynamic> userJson)? onUserRefreshed,
  })  : _tokenStorage = tokenStorage,
        _dio = dio,
        _refreshDio = refreshDio ??
            Dio(
              BaseOptions(
                baseUrl: dio.options.baseUrl,
                connectTimeout: dio.options.connectTimeout,
                receiveTimeout: dio.options.receiveTimeout,
                sendTimeout: dio.options.sendTimeout,
                headers: const <String, dynamic>{
                  'Content-Type': 'application/json',
                  'Accept': 'application/json',
                },
                responseType: ResponseType.json,
              ),
            )..httpClientAdapter = dio.httpClientAdapter,
        _onSessionExpired = onSessionExpired,
        _onUserRefreshed = onUserRefreshed;

  static const String _retriedFlagKey = '_raahai_retried_after_refresh';
  static const String _sessionExpiredMessage =
      'Session expired. Please sign in again.';

  final TokenStorage _tokenStorage;
  final Dio _dio;
  final Dio _refreshDio;
  final SessionExpiredCallback? _onSessionExpired;
  final FutureOr<void> Function(Map<String, dynamic> userJson)? _onUserRefreshed;

  Completer<String?>? _refreshCompleter;

  static bool isPublicAuthPath(String path) {
    final normalized = path.toLowerCase();
    return normalized.endsWith('/auth/login') ||
        normalized.endsWith('/auth/register') ||
        normalized.endsWith('/auth/refresh') ||
        normalized.endsWith('/public/applications');
  }

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (!isPublicAuthPath(options.uri.path)) {
      final accessToken = await _tokenStorage.readAccessToken();
      if (accessToken != null && accessToken.isNotEmpty) {
        options.headers['Authorization'] = 'Bearer $accessToken';
      }
    }
    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final statusCode = err.response?.statusCode;
    final requestOptions = err.requestOptions;

    if (statusCode != 401 || isPublicAuthPath(requestOptions.uri.path)) {
      handler.next(err);
      return;
    }

    // Do not retry infinitely if the retried request still got 401.
    if (requestOptions.extra[_retriedFlagKey] == true) {
      await _handleRefreshFailure();
      handler.next(err);
      return;
    }

    final sentAuthHeader = requestOptions.headers['Authorization']?.toString();
    final sentToken = sentAuthHeader != null && sentAuthHeader.startsWith('Bearer ')
        ? sentAuthHeader.substring(7)
        : null;

    final newAccessToken = await _refreshTokenSingleFlight(sentToken: sentToken);
    if (newAccessToken == null || newAccessToken.isEmpty) {
      handler.next(err);
      return;
    }

    try {
      final retriedOptions = requestOptions.copyWith(
        headers: <String, dynamic>{
          ...requestOptions.headers,
          'Authorization': 'Bearer $newAccessToken',
        },
        extra: <String, dynamic>{
          ...requestOptions.extra,
          _retriedFlagKey: true,
        },
      );
      final response = await _dio.fetch<dynamic>(retriedOptions);
      handler.resolve(response);
    } on DioException catch (retryError) {
      handler.next(retryError);
    } catch (_) {
      handler.next(err);
    }
  }

  Future<String?> _refreshTokenSingleFlight({String? sentToken}) async {
    // If another request already triggered a refresh, wait for its result.
    final inFlight = _refreshCompleter;
    if (inFlight != null) {
      return inFlight.future;
    }

    // If a sibling concurrent request already rotated tokens while our response
    // was arriving on the wire, reuse the newly stored access token without
    // issuing a duplicate /auth/refresh with an already-rotated refresh token.
    final currentAccess = await _tokenStorage.readAccessToken();
    if (currentAccess != null &&
        currentAccess.isNotEmpty &&
        sentToken != null &&
        currentAccess != sentToken) {
      return currentAccess;
    }

    final completer = Completer<String?>();
    _refreshCompleter = completer;

    try {
      final refreshToken = await _tokenStorage.readRefreshToken();
      if (refreshToken == null || refreshToken.isEmpty) {
        await _handleRefreshFailure();
        completer.complete(null);
        return null;
      }

      final response = await _refreshDio.post<Map<String, dynamic>>(
        '/auth/refresh',
        data: <String, dynamic>{'refresh_token': refreshToken},
      );

      final data = response.data;
      final newAccess = data?['access_token']?.toString();
      final newRefresh = data?['refresh_token']?.toString();

      if (newAccess == null ||
          newAccess.isEmpty ||
          newRefresh == null ||
          newRefresh.isEmpty) {
        await _handleRefreshFailure();
        completer.complete(null);
        return null;
      }

      await _tokenStorage.saveTokens(
        accessToken: newAccess,
        refreshToken: newRefresh,
      );

      final userMap = data?['user'];
      if (userMap is Map<String, dynamic> && _onUserRefreshed != null) {
        await _onUserRefreshed(userMap);
      }

      completer.complete(newAccess);
      return newAccess;
    } catch (_) {
      await _handleRefreshFailure();
      if (!completer.isCompleted) {
        completer.complete(null);
      }
      return null;
    } finally {
      _refreshCompleter = null;
    }
  }

  Future<void> _handleRefreshFailure() async {
    await _tokenStorage.clearTokens();
    if (_onSessionExpired != null) {
      await _onSessionExpired(_sessionExpiredMessage);
    }
  }
}
