import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/app_exception.dart';
import '../../../core/network/dio_client.dart';

/// Allowed device platforms in `/notifications/devices`.
enum DevicePlatform {
  android,
  ios,
  web;

  String toApi() {
    switch (this) {
      case DevicePlatform.android:
        return 'ANDROID';
      case DevicePlatform.ios:
        return 'IOS';
      case DevicePlatform.web:
        return 'WEB';
    }
  }

  static DevicePlatform fromApi(String? raw) {
    switch (raw?.toUpperCase().trim()) {
      case 'ANDROID':
        return DevicePlatform.android;
      case 'IOS':
        return DevicePlatform.ios;
      case 'WEB':
      default:
        return DevicePlatform.web;
    }
  }
}

/// Registered device response from `POST /notifications/devices`.
@immutable
class DeviceResponse {
  const DeviceResponse({
    required this.id,
    required this.userId,
    required this.fcmToken,
    required this.platform,
    this.deviceName,
    required this.isActive,
    this.lastSeenAt,
  });

  final String id;
  final String userId;
  final String fcmToken;
  final DevicePlatform platform;
  final String? deviceName;
  final bool isActive;
  final DateTime? lastSeenAt;

  factory DeviceResponse.fromJson(Map<String, dynamic> json) {
    return DeviceResponse(
      id: (json['id'] ?? '').toString(),
      userId: (json['user_id'] ?? '').toString(),
      fcmToken: (json['fcm_token'] ?? '').toString(),
      platform: DevicePlatform.fromApi(json['platform']?.toString()),
      deviceName: json['device_name']?.toString(),
      isActive: json['is_active'] as bool? ?? true,
      lastSeenAt: json['last_seen_at'] != null
          ? DateTime.tryParse(json['last_seen_at'].toString())
          : null,
    );
  }
}

/// Provider for [DeviceRepository].
final deviceRepositoryProvider = Provider<DeviceRepository>((ref) {
  return DeviceRepository(ref.watch(dioProvider));
});

/// Handles FCM device registration and deactivation with the backend.
class DeviceRepository {
  DeviceRepository(this._dio);

  final Dio _dio;

  /// Registers or refreshes an FCM token via `POST /notifications/devices`.
  Future<DeviceResponse> registerDevice({
    required String fcmToken,
    required DevicePlatform platform,
    String? deviceName,
  }) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/notifications/devices',
        data: <String, dynamic>{
          'fcm_token': fcmToken,
          'platform': platform.toApi(),
          if (deviceName != null && deviceName.trim().isNotEmpty)
            'device_name': deviceName.trim(),
        },
      );
      return DeviceResponse.fromJson(response.data ?? const <String, dynamic>{});
    } catch (e) {
      throw AppException.from(e);
    }
  }

  /// Deactivates an FCM token via `DELETE /notifications/devices?fcm_token=...`.
  Future<void> unregisterDevice({required String fcmToken}) async {
    try {
      await _dio.delete<dynamic>(
        '/notifications/devices',
        queryParameters: <String, dynamic>{'fcm_token': fcmToken},
      );
    } catch (e) {
      throw AppException.from(e);
    }
  }
}
