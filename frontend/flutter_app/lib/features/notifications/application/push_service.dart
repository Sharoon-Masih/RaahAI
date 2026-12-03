import 'dart:async';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/firebase_initializer.dart';
import '../../auth/application/logout_controller.dart';
import '../../auth/application/session_controller.dart';
import '../data/device_repository.dart';

/// Abstraction over FCM & platform notification permissions for testability.
abstract interface class PushMessagingAdapter {
  Future<bool> requestPermission();
  Future<String?> getToken();
  Stream<String> get onTokenRefresh;
  Future<({DevicePlatform platform, String deviceName})> getDeviceMetadata();
}

/// Live adapter backed by [FirebaseMessaging], [FlutterLocalNotificationsPlugin],
/// and [DeviceInfoPlugin].
class FirebasePushMessagingAdapter implements PushMessagingAdapter {
  FirebasePushMessagingAdapter({
    FirebaseMessaging? messaging,
    FlutterLocalNotificationsPlugin? localNotifications,
    DeviceInfoPlugin? deviceInfo,
  })  : _messaging = messaging ?? FirebaseMessaging.instance,
        _localNotifications =
            localNotifications ?? FlutterLocalNotificationsPlugin(),
        _deviceInfo = deviceInfo ?? DeviceInfoPlugin();

  final FirebaseMessaging _messaging;
  final FlutterLocalNotificationsPlugin _localNotifications;
  final DeviceInfoPlugin _deviceInfo;

  @override
  Future<bool> requestPermission() async {
    final settings = await _messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );

    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      final androidImpl = _localNotifications
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      await androidImpl?.requestNotificationsPermission();
    }

    return settings.authorizationStatus == AuthorizationStatus.authorized ||
        settings.authorizationStatus == AuthorizationStatus.provisional;
  }

  @override
  Future<String?> getToken() => _messaging.getToken();

  @override
  Stream<String> get onTokenRefresh => _messaging.onTokenRefresh;

  @override
  Future<({DevicePlatform platform, String deviceName})>
      getDeviceMetadata() async {
    if (kIsWeb) {
      final webInfo = await _deviceInfo.webBrowserInfo;
      final browser = webInfo.browserName.name;
      return (platform: DevicePlatform.web, deviceName: '$browser Web');
    }

    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        final info = await _deviceInfo.androidInfo;
        final model = '${info.manufacturer} ${info.model}'.trim();
        return (
          platform: DevicePlatform.android,
          deviceName: model.isEmpty ? 'Android Device' : model,
        );
      case TargetPlatform.iOS:
        final info = await _deviceInfo.iosInfo;
        final name = info.utsname.machine.isNotEmpty
            ? info.utsname.machine
            : info.name;
        return (
          platform: DevicePlatform.ios,
          deviceName: name.isEmpty ? 'iPhone' : name,
        );
      default:
        return (
          platform: DevicePlatform.web,
          deviceName: defaultTargetPlatform.name,
        );
    }
  }
}

/// Coordinates notification permission requests, FCM token registration
/// (`POST /notifications/devices`), token-refresh re-registration, and
/// deactivation on logout (`DELETE /notifications/devices`).
class PushService {
  PushService({
    required Ref ref,
    required DeviceRepository deviceRepository,
    required bool isFirebaseReady,
    PushMessagingAdapter? adapter,
  })  : _ref = ref,
        _deviceRepository = deviceRepository,
        _isFirebaseReady = isFirebaseReady,
        _adapter = adapter ??
            (isFirebaseReady ? FirebasePushMessagingAdapter() : null);

  final Ref _ref;
  final DeviceRepository _deviceRepository;
  final bool _isFirebaseReady;
  final PushMessagingAdapter? _adapter;

  StreamSubscription<String>? _refreshSub;
  bool _registering = false;

  /// Requests permission, fetches the FCM token, registers with backend,
  /// and listens for FCM token rotations while signed in.
  Future<bool> syncDeviceRegistration() async {
    if (!_isFirebaseReady || _adapter == null || _registering) {
      return false;
    }
    if (!_ref.read(sessionControllerProvider).isSignedIn) {
      return false;
    }

    _registering = true;
    try {
      final granted = await _adapter.requestPermission();
      if (!granted) return false;

      final token = await _adapter.getToken();
      if (token == null || token.trim().length < 10) return false;

      await _registerToken(token.trim());
      _listenToTokenRefresh();
      return true;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('PushService.syncDeviceRegistration skipped: $e');
      }
      return false;
    } finally {
      _registering = false;
    }
  }

  Future<void> _registerToken(String token) async {
    if (_adapter == null) return;
    final meta = await _adapter.getDeviceMetadata();
    await _deviceRepository.registerDevice(
      fcmToken: token,
      platform: meta.platform,
      deviceName: meta.deviceName,
    );
    _ref.read(currentFcmTokenProvider.notifier).state = token;
  }

  void _listenToTokenRefresh() {
    if (_adapter == null || _refreshSub != null) return;
    _refreshSub = _adapter.onTokenRefresh.listen((newToken) async {
      if (newToken.trim().length < 10) return;
      if (!_ref.read(sessionControllerProvider).isSignedIn) return;
      try {
        await _registerToken(newToken.trim());
      } catch (e) {
        if (kDebugMode) {
          debugPrint('PushService token refresh failed: $e');
        }
      }
    });
  }

  /// Deactivates the current FCM token on the backend and stops listening
  /// for token refreshes. Safe no-op when no FCM token is registered.
  Future<void> deactivateCurrentDevice() async {
    await _refreshSub?.cancel();
    _refreshSub = null;

    final token = _ref.read(currentFcmTokenProvider);
    if (token == null || token.trim().length < 10) return;

    try {
      await _deviceRepository.unregisterDevice(fcmToken: token.trim());
    } catch (e) {
      if (kDebugMode) {
        debugPrint('PushService.deactivateCurrentDevice failed: $e');
      }
    }
  }

  void dispose() {
    _refreshSub?.cancel();
    _refreshSub = null;
  }
}

/// Global [PushService] provider.
final pushServiceProvider = Provider<PushService>((ref) {
  final service = PushService(
    ref: ref,
    deviceRepository: ref.watch(deviceRepositoryProvider),
    isFirebaseReady: ref.watch(firebaseReadyProvider),
  );
  ref.onDispose(service.dispose);
  return service;
});

/// Watches [sessionControllerProvider] and automatically registers the device
/// when the user signs in (via splash restore, login, or register).
final pushSessionLifecycleProvider = Provider<void>((ref) {
  ref.listen<SessionState>(
    sessionControllerProvider,
    (previous, next) {
      if (next.isSignedIn && previous?.isSignedIn != true) {
        ref.read(pushServiceProvider).syncDeviceRegistration();
      }
    },
    fireImmediately: true,
  );
});
