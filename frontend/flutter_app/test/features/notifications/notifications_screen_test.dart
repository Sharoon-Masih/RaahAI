import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:raahai/core/network/dio_client.dart';
import 'package:raahai/core/router/app_router.dart';
import 'package:raahai/core/router/app_routes.dart';
import 'package:raahai/core/storage/token_storage.dart';
import 'package:raahai/core/theme/app_theme.dart';
import 'package:raahai/core/widgets/empty_state.dart';
import 'package:raahai/features/applicant/presentation/applicant_case_detail_screen.dart';
import 'package:raahai/features/auth/application/session_controller.dart';
import 'package:raahai/features/auth/data/models/user_model.dart';
import 'package:raahai/features/notifications/application/notifications_controller.dart';
import 'package:raahai/features/notifications/data/notifications_repository.dart';
import 'package:raahai/features/notifications/presentation/notifications_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _NotifScreenAdapter implements HttpClientAdapter {
  _NotifScreenAdapter(this.onFetch);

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

  const applicant = User(
    id: 'u-1',
    fullName: 'Ahmed Raza',
    role: UserRole.applicant,
    isActive: true,
  );

  group('NotificationsScreen Tests (T3.5)', () {
    testWidgets('Shows EmptyState when there are no notifications', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final storage = SecureTokenStorage(forceWebFallback: true);
      final repo = NotificationsRepository(
        createDioClient(
          httpClientAdapter: _NotifScreenAdapter(
            (_) async => _json(200, {
              'unread_count': 0,
              'pagination': {
                'page': 1,
                'limit': 20,
                'total_records': 0,
                'total_pages': 0,
                'has_next': false,
                'has_prev': false,
              },
              'data': <dynamic>[],
            }),
          ),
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
            user: applicant,
            accessToken: 'acc',
            refreshToken: 'ref',
          );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.light,
            home: const NotificationsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(EmptyState), findsOneWidget);
      expect(find.text('No notifications yet'), findsOneWidget);
    });

    testWidgets('Groups Today/Earlier, marks read on tap, and navigates to case detail', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final storage = SecureTokenStorage(forceWebFallback: true);
      final now = DateTime.now();
      final yesterday = now.subtract(const Duration(days: 1));
      var markReadCalled = false;

      final repo = NotificationsRepository(
        createDioClient(
          httpClientAdapter: _NotifScreenAdapter((options) async {
            if (options.method == 'GET') {
              return _json(200, {
                'unread_count': 1,
                'pagination': {
                  'page': 1,
                  'limit': 20,
                  'total_records': 2,
                  'total_pages': 1,
                  'has_next': false,
                  'has_prev': false,
                },
                'data': [
                  {
                    'id': 'n-today',
                    'application_id': 'app-900',
                    'event_type': 'OBJECTION_RAISED',
                    'title': 'Needs your update',
                    'body': 'Please clarify monthly income.',
                    'data': {
                      'event_type': 'OBJECTION_RAISED',
                      'application_id': 'app-900',
                    },
                    'delivery_status': 'SENT',
                    'is_read': false,
                    'created_at': now.toIso8601String(),
                  },
                  {
                    'id': 'n-old',
                    'application_id': 'app-800',
                    'event_type': 'CASE_COMPLETED',
                    'title': 'Case completed',
                    'body': 'Support delivered.',
                    'data': {
                      'event_type': 'CASE_COMPLETED',
                      'application_id': 'app-800',
                    },
                    'delivery_status': 'SENT',
                    'is_read': true,
                    'created_at': yesterday.toIso8601String(),
                  },
                ],
              });
            }
            if (options.method == 'PATCH' &&
                options.uri.path.endsWith('/n-today/read')) {
              markReadCalled = true;
              return _json(200, {
                'id': 'n-today',
                'application_id': 'app-900',
                'event_type': 'OBJECTION_RAISED',
                'title': 'Needs your update',
                'body': 'Please clarify monthly income.',
                'data': {
                  'event_type': 'OBJECTION_RAISED',
                  'application_id': 'app-900',
                },
                'delivery_status': 'SENT',
                'is_read': true,
                'created_at': now.toIso8601String(),
              });
            }
            return _json(200, {'success': true});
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
            user: applicant,
            accessToken: 'acc',
            refreshToken: 'ref',
          );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: Consumer(
            builder: (context, ref, _) {
              final router = ref.watch(appRouterProvider);
              WidgetsBinding.instance.addPostFrameCallback((_) {
                router.go(AppRoutes.notifications);
              });
              return MaterialApp.router(
                theme: AppTheme.light,
                routerConfig: router,
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Today'), findsOneWidget);
      expect(find.text('Earlier'), findsOneWidget);
      expect(find.text('Mark all read'), findsOneWidget);

      await tester.tap(find.text('Needs your update'));
      await tester.pumpAndSettle();

      expect(markReadCalled, isTrue);
      expect(container.read(unreadNotificationsCountProvider), 0);
      expect(find.byType(ApplicantCaseDetailScreen), findsOneWidget);
    });
  });
}
