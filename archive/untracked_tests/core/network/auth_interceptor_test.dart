// test/core/network/auth_interceptor_test.dart

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_app/core/network/auth_interceptor.dart';
import 'package:flutter_app/core/storage/token_storage.dart';
import 'package:flutter_app/features/auth/application/session_controller.dart';
import 'package:flutter_app/features/auth/data/models/user_model.dart';

class MockTokenStorage extends TokenStorage {
  String? access;
  String? refresh;
  User? user;
  bool cleared = false;

  MockTokenStorage({this.access, this.refresh, this.user});

  @override
  Future<String?> getAccessToken() async => access;

  @override
  Future<String?> getRefreshToken() async => refresh;

  @override
  Future<void> saveTokens({required String accessToken, required String refreshToken}) async {
    access = accessToken;
    refresh = refreshToken;
  }

  @override
  Future<void> saveUser(User u) async {
    user = u;
  }

  @override
  Future<void> clearAll() async {
    access = null;
    refresh = null;
    user = null;
    cleared = true;
  }
}

void main() {
  group('AuthInterceptor Tests', () {
    late MockTokenStorage mockStorage;
    late SessionController sessionController;
    late Dio mainDio;
    late Dio refreshDio;
    late AuthInterceptor interceptor;

    setUp(() {
      mockStorage = MockTokenStorage(
        access: 'initial_access_token',
        refresh: 'initial_refresh_token',
      );
      sessionController = SessionController(mockStorage);

      mainDio = Dio();
      refreshDio = Dio();

      interceptor = AuthInterceptor(
        dio: mainDio,
        tokenStorage: mockStorage,
        sessionController: sessionController,
        refreshDio: refreshDio,
      );
    });

    test('attaches Authorization header for protected endpoints', () async {
      final options = RequestOptions(path: '/cases');
      final handler = RequestInterceptorHandler();

      interceptor.onRequest(options, handler);

      // Allow microtask to complete async token lookup
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(options.headers['Authorization'], 'Bearer initial_access_token');
    });

    test('does NOT attach Authorization header for /auth/login', () async {
      final options = RequestOptions(path: '/auth/login');
      final handler = RequestInterceptorHandler();

      interceptor.onRequest(options, handler);
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(options.headers.containsKey('Authorization'), false);
    });

    test('does NOT attach Authorization header for /auth/register', () async {
      final options = RequestOptions(path: '/auth/register');
      final handler = RequestInterceptorHandler();

      interceptor.onRequest(options, handler);
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(options.headers.containsKey('Authorization'), false);
    });

    test('does NOT attach Authorization header for /auth/refresh', () async {
      final options = RequestOptions(path: '/auth/refresh');
      final handler = RequestInterceptorHandler();

      interceptor.onRequest(options, handler);
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(options.headers.containsKey('Authorization'), false);
    });
  });
}
