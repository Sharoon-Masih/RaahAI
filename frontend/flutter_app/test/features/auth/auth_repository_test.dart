import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:raahai/core/network/app_exception.dart';
import 'package:raahai/core/network/dio_client.dart';
import 'package:raahai/features/auth/data/auth_repository.dart';
import 'package:raahai/features/auth/data/models/auth_response.dart';
import 'package:raahai/features/auth/data/models/user_model.dart';

class _StubAdapter implements HttpClientAdapter {
  _StubAdapter(this.handler);

  final Future<ResponseBody> Function(
    RequestOptions options,
    Map<String, dynamic>? body,
  ) handler;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    Map<String, dynamic>? decoded;
    if (requestStream != null) {
      final bytes = await requestStream.expand((e) => e).toList();
      if (bytes.isNotEmpty) {
        decoded = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      }
    }
    return handler(options, decoded);
  }
}

ResponseBody _json(int status, Map<String, dynamic> data) {
  return ResponseBody.fromString(
    jsonEncode(data),
    status,
    headers: const <String, List<String>>{
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

void main() {
  const userJson = <String, dynamic>{
    'id': 'e4f1d0e9-09d2-4b5b-b581-85e2b16cf41e',
    'full_name': 'Ahmed Raza',
    'email': 'ahmed@example.com',
    'phone': '+923001112233',
    'role': 'APPLICANT',
    'city': 'Karachi',
    'is_active': true,
    'created_at': '2026-12-02T17:50:41.092962',
  };

  const authJson = <String, dynamic>{
    'access_token': 'acc-token',
    'refresh_token': 'ref-token',
    'token_type': 'bearer',
    'expires_in_minutes': 60,
    'user': userJson,
  };

  group('AuthResponse & AuthRepository Tests (T2.4)', () {
    test('Parses AuthResponse and User from real contract payload', () {
      final parsed = AuthResponse.fromJson(authJson);
      expect(parsed.accessToken, 'acc-token');
      expect(parsed.refreshToken, 'ref-token');
      expect(parsed.expiresInMinutes, 60);
      expect(parsed.user.role, UserRole.applicant);
      expect(parsed.user.fullName, 'Ahmed Raza');
    });

    test('Repository methods hit exact paths and parse responses', () async {
      final calledPaths = <String>[];
      final adapter = _StubAdapter((options, body) async {
        calledPaths.add('${options.method} ${options.uri.path}');
        if (options.uri.path.endsWith('/auth/register') ||
            options.uri.path.endsWith('/auth/login') ||
            options.uri.path.endsWith('/auth/refresh')) {
          return _json(200, authJson);
        }
        if (options.uri.path.endsWith('/auth/logout')) {
          return _json(200, {'success': true, 'message': 'Logged out successfully.'});
        }
        if (options.uri.path.endsWith('/users/me')) {
          if (options.method == 'PATCH') {
            return _json(200, {
              ...userJson,
              'city': body?['city'] ?? 'Lahore',
            });
          }
          return _json(200, userJson);
        }
        return _json(404, {'detail': 'Not found'});
      });

      final repo = AuthRepository(createDioClient(httpClientAdapter: adapter));

      final reg = await repo.register(
        fullName: 'Ahmed Raza',
        phone: '+923001112233',
        password: 'User@123',
        city: 'Karachi',
      );
      expect(reg.user.role, UserRole.applicant);

      final login = await repo.login(
        identifier: '+923001112233',
        password: 'User@123',
      );
      expect(login.accessToken, 'acc-token');

      final refreshed = await repo.refresh(refreshToken: 'ref-token');
      expect(refreshed.refreshToken, 'ref-token');

      final me = await repo.getMe();
      expect(me.email, 'ahmed@example.com');

      final updated = await repo.updateMe(city: 'Karachi South');
      expect(updated.city, 'Karachi South');

      await repo.logout(refreshToken: 'ref-token', fcmToken: 'fcm-1');

      expect(calledPaths, [
        'POST /api/v1/auth/register',
        'POST /api/v1/auth/login',
        'POST /api/v1/auth/refresh',
        'GET /api/v1/users/me',
        'PATCH /api/v1/users/me',
        'POST /api/v1/auth/logout',
      ]);
    });

    test('Repository wraps 401 errors into UnauthorizedException', () async {
      final adapter = _StubAdapter(
        (_, __) async => _json(401, {
          'success': false,
          'error': 'UNAUTHORIZED',
          'detail': 'Invalid credentials.',
        }),
      );
      final repo = AuthRepository(createDioClient(httpClientAdapter: adapter));

      expect(
        () => repo.login(identifier: 'wrong@raahai.org', password: 'bad'),
        throwsA(isA<UnauthorizedException>()),
      );
    });
  });
}
