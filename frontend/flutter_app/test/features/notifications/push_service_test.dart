import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:raahai/core/config/firebase_initializer.dart';
import 'package:raahai/core/network/dio_client.dart';
import 'package:raahai/core/storage/token_storage.dart';
import 'package:raahai/features/auth/application/logout_controller.dart';
import 'package:raahai/features/auth/application/session_controller.dart';
import 'package:raahai/features/auth/data/models/user_model.dart';
import 'package:raahai/features/notifications/application/push_service.dart';
import 'package:raahai/features/notifications/data/device_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakePushAdapter implements PushMessagingAdapter {
  _FakePushAdapter();

  final bool permissionGranted = true;
  final String initialToken = 'mock-fcm-token-123456';
  final DevicePlatform platform = DevicePlatform.android;
  final String deviceName = 'Pixel 8';
  final StreamController<String> _refreshController =
      StreamController<String>.broadcast();

  bool requestedPermission = false;

  void emitTokenRefresh(String token) => _refreshController.add(token);

  @override
  Future<({String deviceName, DevicePlatform platform})>
      getDeviceMetadata() async =>
          (platform: platform, deviceName: deviceName);

  @override
  Future<String?> getToken() async => initialToken;

  @override
  Stream<String> get onTokenRefresh => _refreshController.stream;

  @override
  Future<bool> requestPermission() async {
    requestedPermission = true;
    return permissionGranted;
  }

  Future<void> dispose() => _refreshController.close();
}

class _DeviceStubAdapter implements HttpClientAdapter {
  _DeviceStubAdapter(this.onFetch);

  final Future<ResponseBody> Function(
    RequestOptions options,
    Map<String, dynamic>? body,
  ) onFetch;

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
    return onFetch(options, decoded);
  }
}

ResponseBody _json(int status, Map<String, dynamic> body) {
  return ResponseBody.fromString(
    jsonEncode(body),
    status,
    headers: const <String, List<String>>{
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const user = User(
    id: 'u-1',
    fullName: 'Ahmed Raza',
    phone: '+923001112233',
    role: UserRole.applicant,
    isActive: true,
  );

  group('PushService & DeviceRepository Tests (T3.2)', () {
    test('Registers on sign-in, re-registers on refresh, deactivates on logout', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = SecureTokenStorage(forceWebFallback: true);
      final fakeAdapter = _FakePushAdapter();
      addTearDown(fakeAdapter.dispose);

      final calls = <({String method, String path, dynamic data, Map<String, dynamic> query})>[];

      final repo = DeviceRepository(
        createDioClient(
          httpClientAdapter: _DeviceStubAdapter((options, body) async {
            calls.add((
              method: options.method,
              path: options.uri.path,
              data: body,
              query: options.queryParameters,
            ));
            if (options.method == 'POST') {
              return _json(201, {
                'id': 'dev-1',
                'user_id': 'u-1',
                'fcm_token': body?['fcm_token'] ?? '',
                'platform': body?['platform'] ?? 'ANDROID',
                'device_name': body?['device_name'],
                'is_active': true,
                'last_seen_at': '2026-12-03T02:00:00',
              });
            }
            return _json(200, {'success': true});
          }),
        ),
      );

      final container = ProviderContainer(
        overrides: [
          tokenStorageProvider.overrideWithValue(storage),
          firebaseReadyProvider.overrideWith((_) => true),
          deviceRepositoryProvider.overrideWithValue(repo),
          pushServiceProvider.overrideWith((ref) {
            final svc = PushService(
              ref: ref,
              deviceRepository: ref.watch(deviceRepositoryProvider),
              isFirebaseReady: true,
              adapter: fakeAdapter,
            );
            ref.onDispose(svc.dispose);
            return svc;
          }),
        ],
      );
      addTearDown(container.dispose);

      await container.read(sessionControllerProvider.notifier).setSignedIn(
            user: user,
            accessToken: 'acc',
            refreshToken: 'ref',
          );

      final ok = await container.read(pushServiceProvider).syncDeviceRegistration();
      expect(ok, isTrue);
      expect(fakeAdapter.requestedPermission, isTrue);
      expect(container.read(currentFcmTokenProvider), 'mock-fcm-token-123456');
      expect(calls.length, 1);
      expect(calls[0].method, 'POST');
      expect(calls[0].path, '/api/v1/notifications/devices');
      expect((calls[0].data as Map<String, dynamic>)['platform'], 'ANDROID');
      expect((calls[0].data as Map<String, dynamic>)['device_name'], 'Pixel 8');

      // Token refresh re-registers automatically
      fakeAdapter.emitTokenRefresh('rotated-fcm-token-789');
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(container.read(currentFcmTokenProvider), 'rotated-fcm-token-789');
      expect(calls.length, 2);

      // Logout deactivation
      await container.read(pushServiceProvider).deactivateCurrentDevice();
      expect(calls.length, 3);
      expect(calls[2].method, 'DELETE');
      expect(calls[2].query['fcm_token'], 'rotated-fcm-token-789');
    });

    test('No-op when ENABLE_FCM is false (isFirebaseReady == false)', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = SecureTokenStorage(forceWebFallback: true);
      final fakeAdapter = _FakePushAdapter();
      addTearDown(fakeAdapter.dispose);

      final repo = DeviceRepository(
        createDioClient(
          httpClientAdapter: _DeviceStubAdapter(
            (_, __) async => _json(500, {'detail': 'Should not be called'}),
          ),
        ),
      );

      final container = ProviderContainer(
        overrides: [
          tokenStorageProvider.overrideWithValue(storage),
          firebaseReadyProvider.overrideWith((_) => false),
          deviceRepositoryProvider.overrideWithValue(repo),
          pushServiceProvider.overrideWith((ref) {
            return PushService(
              ref: ref,
              deviceRepository: ref.watch(deviceRepositoryProvider),
              isFirebaseReady: false,
              adapter: fakeAdapter,
            );
          }),
        ],
      );
      addTearDown(container.dispose);

      final ok = await container.read(pushServiceProvider).syncDeviceRegistration();
      expect(ok, isFalse);
      expect(fakeAdapter.requestedPermission, isFalse);
    });
  });
}
