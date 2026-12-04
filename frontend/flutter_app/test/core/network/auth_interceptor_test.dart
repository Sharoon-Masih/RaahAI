import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:raahai/core/network/auth_interceptor.dart';
import 'package:raahai/core/network/dio_client.dart';
import 'package:raahai/core/storage/token_storage.dart';
import 'package:raahai/features/auth/application/session_controller.dart';
import 'package:raahai/features/auth/data/models/user_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

typedef _AdapterHandler = Future<ResponseBody> Function(
  RequestOptions options,
  dynamic decodedBody,
);

class _FakeHttpClientAdapter implements HttpClientAdapter {
  _FakeHttpClientAdapter(this._onFetch);

  final _AdapterHandler _onFetch;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    dynamic decodedBody;
    if (requestStream != null) {
      final bytes = await requestStream.expand((chunk) => chunk).toList();
      if (bytes.isNotEmpty) {
        decodedBody = jsonDecode(utf8.decode(bytes));
      }
    } else if (options.data != null) {
      decodedBody = options.data;
    }

    return _onFetch(options, decodedBody);
  }
}

ResponseBody _jsonResponse(int statusCode, Map<String, dynamic> body) {
  return ResponseBody.fromString(
    jsonEncode(body),
    statusCode,
    headers: const <String, List<String>>{
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const userJson = <String, dynamic>{
    'id': 'e4f1d0e9-09d2-4b5b-b581-85e2b16cf41e',
    'full_name': 'Ahmed Raza',
    'email': 'ahmed@example.com',
    'phone': '+923001112233',
    'role': 'APPLICANT',
    'city': 'Karachi',
    'is_active': true,
  };

  group('AuthInterceptor Tests (T2.3)', () {
    test('Attaches Bearer token on protected routes but skips login/register/refresh', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = SecureTokenStorage(forceWebFallback: true);
      await storage.saveTokens(
        accessToken: 'active_jwt',
        refreshToken: 'refresh_jwt',
      );

      final seenAuthHeaders = <String, String?>{};
      final adapter = _FakeHttpClientAdapter((options, _) async {
        seenAuthHeaders[options.uri.path] =
            options.headers['Authorization']?.toString();
        return _jsonResponse(200, {'ok': true});
      });

      final dio = createDioClient(httpClientAdapter: adapter);
      dio.interceptors.insert(0, AuthInterceptor(tokenStorage: storage, dio: dio));

      await dio.post<dynamic>('/auth/login', data: {'identifier': 'a', 'password': 'b'});
      await dio.post<dynamic>('/auth/register', data: {'full_name': 'A'});
      await dio.post<dynamic>('/auth/refresh', data: {'refresh_token': 'refresh_jwt'});
      await dio.get<dynamic>('/users/me');
      await dio.post<dynamic>('/auth/logout', data: {});

      expect(seenAuthHeaders['/api/v1/auth/login'], isNull);
      expect(seenAuthHeaders['/api/v1/auth/register'], isNull);
      expect(seenAuthHeaders['/api/v1/auth/refresh'], isNull);
      expect(seenAuthHeaders['/api/v1/users/me'], 'Bearer active_jwt');
      expect(seenAuthHeaders['/api/v1/auth/logout'], 'Bearer active_jwt');
    });

    test('Ten parallel 401s cause EXACTLY ONE POST /auth/refresh and retry all 10', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = SecureTokenStorage(forceWebFallback: true);
      await storage.saveTokens(
        accessToken: 'expired_access_1',
        refreshToken: 'refresh_token_1',
      );

      var refreshCallCount = 0;
      var protectedSuccessCount = 0;

      final adapter = _FakeHttpClientAdapter((options, decodedBody) async {
        if (options.uri.path.endsWith('/auth/refresh')) {
          refreshCallCount++;
          // Simulate slight async delay so all 10 parallel 401s contend on the lock
          await Future<void>.delayed(const Duration(milliseconds: 30));

          final bodyMap = decodedBody as Map<String, dynamic>?;
          expect(bodyMap?['refresh_token'], 'refresh_token_1');

          return _jsonResponse(200, {
            'access_token': 'fresh_access_2',
            'refresh_token': 'rotated_refresh_2',
            'token_type': 'bearer',
            'expires_in_minutes': 60,
            'user': userJson,
          });
        }

        final authHeader = options.headers['Authorization']?.toString();
        if (authHeader == 'Bearer expired_access_1') {
          return _jsonResponse(401, {
            'success': false,
            'error': 'UNAUTHORIZED',
            'detail': 'Token expired',
          });
        }

        if (authHeader == 'Bearer fresh_access_2') {
          protectedSuccessCount++;
          return _jsonResponse(200, const {'data': <dynamic>[]});
        }

        return _jsonResponse(401, {'detail': 'Unexpected auth header: $authHeader'});
      });

      final dio = createDioClient(httpClientAdapter: adapter);
      dio.interceptors.insert(0, AuthInterceptor(tokenStorage: storage, dio: dio));

      final responses = await Future.wait(
        List.generate(10, (_) => dio.get<dynamic>('/applications/my')),
      );

      expect(responses.length, 10);
      for (final res in responses) {
        expect(res.statusCode, 200);
      }
      expect(refreshCallCount, 1);
      expect(protectedSuccessCount, 10);

      final updatedPair = await storage.readTokenPair();
      expect(updatedPair?.accessToken, 'fresh_access_2');
      expect(updatedPair?.refreshToken, 'rotated_refresh_2');
    });

    test('Failed refresh clears session and triggers redirect to /login with message', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = SecureTokenStorage(forceWebFallback: true);
      final sessionController = SessionController(storage);

      await sessionController.setSignedIn(
        user: User.fromJson(userJson),
        accessToken: 'expired_access',
        refreshToken: 'revoked_refresh',
      );

      String? expiredNotice;
      var navigatedToLogin = false;
      var refreshCalls = 0;

      final adapter = _FakeHttpClientAdapter((options, _) async {
        if (options.uri.path.endsWith('/auth/refresh')) {
          refreshCalls++;
          await Future<void>.delayed(const Duration(milliseconds: 20));
          return _jsonResponse(401, {
            'success': false,
            'error': 'UNAUTHORIZED',
            'detail': 'Refresh token revoked',
          });
        }
        return _jsonResponse(401, {'detail': 'Token expired'});
      });

      final dio = createDioClient(httpClientAdapter: adapter);
      dio.interceptors.insert(
        0,
        AuthInterceptor(
          tokenStorage: storage,
          dio: dio,
          onSessionExpired: (message) async {
            expiredNotice = message;
            await sessionController.signOut(message: message);
            navigatedToLogin = true;
          },
        ),
      );

      final futures = List.generate(
        5,
        (_) => dio.get<dynamic>('/applications/my').then<Response<dynamic>?>(
              (r) => r,
              onError: (_) => null,
            ),
      );
      final results = await Future.wait(futures);

      expect(results.every((r) => r == null), isTrue);
      expect(refreshCalls, 1);
      expect(navigatedToLogin, isTrue);
      expect(expiredNotice?.toLowerCase(), contains('session expired'));
      expect(sessionController.state.status, AuthStatus.signedOut);
      expect(await storage.readTokenPair(), isNull);
    });
  });
}
