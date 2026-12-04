import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:raahai/core/network/dio_client.dart';
import 'package:raahai/core/storage/token_storage.dart';
import 'package:raahai/features/auth/application/session_controller.dart';
import 'package:raahai/features/auth/data/models/user_model.dart';
import 'package:raahai/features/notifications/application/notifications_controller.dart';
import 'package:raahai/features/notifications/application/push_message_handler.dart';
import 'package:raahai/features/notifications/data/notifications_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _NotifStubAdapter implements HttpClientAdapter {
  _NotifStubAdapter(this.onFetch);

  final Future<ResponseBody> Function(RequestOptions options) onFetch;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) =>
      onFetch(options);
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
    role: UserRole.applicant,
    isActive: true,
  );

  Map<String, dynamic> notifJson(String id, {bool isRead = false}) => {
        'id': id,
        'application_id': 'app-1',
        'event_type': 'APPLICATION_APPROVED',
        'title': 'Application Approved',
        'body': 'Case $id approved',
        'data': {'event_type': 'APPLICATION_APPROVED', 'application_id': 'app-1'},
        'delivery_status': 'SENT',
        'is_read': isRead,
        'created_at': '2026-12-03T02:00:00',
      };

  group('NotificationsController Tests (T3.4)', () {
    test('Tracks unreadCount across load, markOneRead, markAllRead, and push tick refresh', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = SecureTokenStorage(forceWebFallback: true);
      var fetchCount = 0;

      final repo = NotificationsRepository(
        createDioClient(
          httpClientAdapter: _NotifStubAdapter((options) async {
            if (options.method == 'GET' && options.uri.path.endsWith('/notifications')) {
              fetchCount++;
              final page = int.tryParse(options.queryParameters['page']?.toString() ?? '1') ?? 1;
              if (page == 1) {
                return _json(200, {
                  'unread_count': fetchCount > 1 ? 3 : 2,
                  'pagination': {
                    'page': 1,
                    'limit': 20,
                    'total_records': 3,
                    'total_pages': 2,
                    'has_next': true,
                    'has_prev': false,
                  },
                  'data': [notifJson('n-1'), notifJson('n-2')],
                });
              }
              return _json(200, {
                'unread_count': 2,
                'pagination': {
                  'page': 2,
                  'limit': 20,
                  'total_records': 3,
                  'total_pages': 2,
                  'has_next': false,
                  'has_prev': true,
                },
                'data': [notifJson('n-3', isRead: true)],
              });
            }
            if (options.method == 'PATCH' && options.uri.path.endsWith('/read')) {
              return _json(200, notifJson('n-1', isRead: true));
            }
            if (options.method == 'POST' && options.uri.path.endsWith('/read-all')) {
              return _json(200, {'success': true});
            }
            return _json(404, {'detail': 'Not found'});
          }),
        ),
      );

      final container = ProviderContainer(
        overrides: [
          tokenStorageProvider.overrideWithValue(storage),
          notificationsRepositoryProvider.overrideWithValue(repo),
        ],
      );
      addTearDown(container.dispose);

      await container.read(sessionControllerProvider.notifier).setSignedIn(
            user: user,
            accessToken: 'acc',
            refreshToken: 'ref',
          );

      // Initial load on sign-in
      container.read(notificationsControllerProvider);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(container.read(unreadNotificationsCountProvider), 2);
      expect(container.read(notificationsControllerProvider).items.length, 2);

      // Load more pagination
      await container.read(notificationsControllerProvider.notifier).loadMore();
      expect(container.read(notificationsControllerProvider).items.length, 3);
      expect(container.read(notificationsControllerProvider).hasMore, isFalse);

      // Mark one read -> unread_count drops from 2 to 1
      await container.read(notificationsControllerProvider.notifier).markOneRead('n-1');
      expect(container.read(unreadNotificationsCountProvider), 1);

      // Mark all read -> unread_count becomes 0
      await container.read(notificationsControllerProvider.notifier).markAllRead();
      expect(container.read(unreadNotificationsCountProvider), 0);

      // Push arrival bumps pushReceivedTickProvider and triggers refresh
      final beforeFetches = fetchCount;
      container.read(pushReceivedTickProvider.notifier).state++;
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(fetchCount, greaterThan(beforeFetches));
      expect(container.read(unreadNotificationsCountProvider), 3);
    });
  });
}
