import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/application/session_controller.dart';
import '../../features/auth/data/models/user_model.dart';
import '../config/app_config.dart';
import '../router/app_router.dart';
import '../router/app_routes.dart';
import '../storage/token_storage.dart';
import 'auth_interceptor.dart';
import 'safe_debug_log_interceptor.dart';

/// Shared request/connect/receive timeout (15 seconds per Section 2 / T2.1).
const Duration kApiTimeout = Duration(seconds: 15);

/// Single shared [Dio] instance provider configured for RaahAI v2 backend,
/// wired with [AuthInterceptor] (Bearer header + single-flight silent refresh)
/// and debug-only redacted logging.
final dioProvider = Provider<Dio>((ref) {
  final tokenStorage = ref.watch(tokenStorageProvider);
  final dio = createDioClient();

  dio.interceptors.insert(
    0,
    AuthInterceptor(
      tokenStorage: tokenStorage,
      dio: dio,
      onUserRefreshed: (userJson) {
        ref.read(sessionControllerProvider.notifier).updateUser(
              User.fromJson(userJson),
            );
      },
      onSessionExpired: (message) async {
        await ref.read(sessionControllerProvider.notifier).signOut(
              message: message,
            );
        ref.read(appRouterProvider).go(AppRoutes.login);
      },
    ),
  );

  return dio;
});

/// Builds a configured [Dio] instance with base URL, 15s timeouts, JSON headers,
/// and debug-only token-redacted logging.
Dio createDioClient({
  String? baseUrl,
  HttpClientAdapter? httpClientAdapter,
  Iterable<Interceptor> extraInterceptors = const [],
}) {
  final dio = Dio(
    BaseOptions(
      baseUrl: baseUrl ?? AppConfig.fullApiUrl,
      connectTimeout: kApiTimeout,
      receiveTimeout: kApiTimeout,
      sendTimeout: kIsWeb ? null : kApiTimeout,
      headers: const <String, dynamic>{
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
      responseType: ResponseType.json,
    ),
  );

  if (httpClientAdapter != null) {
    dio.httpClientAdapter = httpClientAdapter;
  }

  for (final interceptor in extraInterceptors) {
    dio.interceptors.add(interceptor);
  }

  if (kDebugMode) {
    dio.interceptors.add(SafeDebugLogInterceptor());
  }

  return dio;
}
