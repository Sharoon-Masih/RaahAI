import 'dart:async';
import 'dart:convert';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/firebase_initializer.dart';
import '../../../core/router/app_router.dart';
import '../../../core/router/app_routes.dart';
import '../../auth/application/session_controller.dart';
import '../../auth/data/models/user_model.dart';
import '../../volunteer/application/volunteer_home_controller.dart';
import '../../volunteer/data/models/volunteer_task_models.dart';
import '../../volunteer/data/volunteer_tasks_repository.dart';
import 'push_payload_router.dart';

/// Event emitted when a push arrives while the app is in the foreground.
@immutable
class ForegroundPushBanner {
  const ForegroundPushBanner({
    required this.id,
    required this.title,
    required this.body,
    required this.payload,
  });

  final String id;
  final String title;
  final String body;
  final PushPayload payload;
}

/// Active foreground push banner shown by `InAppPushBannerHost`.
final foregroundPushBannerProvider =
    StateProvider<ForegroundPushBanner?>((ref) => null);

/// Incremented whenever a push notification is received so notification lists
/// and case detail screens can refresh automatically.
final pushReceivedTickProvider = StateProvider<int>((ref) => 0);

/// Stores a deep-link route received from a terminated-state notification tap
/// until authentication completes.
final pendingPushDeepLinkProvider = StateProvider<String?>((ref) => null);

/// Stores raw [PushPayload] when a terminated-state volunteer notification lacks
/// `dispatch_id` and must resolve `application_id` -> `dispatch_id` after login.
final pendingPushPayloadProvider = StateProvider<PushPayload?>((ref) => null);

/// Handles foreground, background, and terminated FCM messages + deep links.
class PushMessageHandler {
  PushMessageHandler({
    required Ref ref,
    required bool isFirebaseReady,
    FirebaseMessaging? messaging,
    FlutterLocalNotificationsPlugin? localNotifications,
  })  : _ref = ref,
        _isFirebaseReady = isFirebaseReady,
        _messaging = messaging ??
            (isFirebaseReady ? FirebaseMessaging.instance : null),
        _localNotifications =
            localNotifications ?? FlutterLocalNotificationsPlugin();

  static const String _androidChannelId = 'raahai_alerts';
  static const String _androidChannelName = 'RaahAI Case Alerts';

  final Ref _ref;
  final bool _isFirebaseReady;
  final FirebaseMessaging? _messaging;
  final FlutterLocalNotificationsPlugin _localNotifications;

  StreamSubscription<RemoteMessage>? _foregroundSub;
  StreamSubscription<RemoteMessage>? _openedAppSub;
  bool _initialized = false;

  /// Attaches foreground, background-tap, and terminated-tap listeners.
  /// Safe no-op when `ENABLE_FCM=false` or Firebase is not initialized.
  Future<void> initialize() async {
    if (_initialized || !_isFirebaseReady || _messaging == null) return;
    _initialized = true;

    await _initLocalNotifications();

    _foregroundSub = FirebaseMessaging.onMessage.listen(handleForegroundMessage);
    _openedAppSub =
        FirebaseMessaging.onMessageOpenedApp.listen(handleMessageTap);

    try {
      final initialMessage = await _messaging.getInitialMessage();
      if (initialMessage != null) {
        handleMessageTap(initialMessage);
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('PushMessageHandler.getInitialMessage skipped: $e');
      }
    }
  }

  Future<void> _initLocalNotifications() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;

    try {
      const androidSettings =
          AndroidInitializationSettings('@mipmap/ic_launcher');
      const initSettings = InitializationSettings(android: androidSettings);

      await _localNotifications.initialize(
        initSettings,
        onDidReceiveNotificationResponse: (details) {
          final rawPayload = details.payload;
          if (rawPayload == null || rawPayload.isEmpty) return;
          try {
            final decoded = jsonDecode(rawPayload);
            if (decoded is Map<String, dynamic>) {
              unawaited(handleTapData(decoded));
            }
          } catch (_) {
            // Ignore malformed local payload
          }
        },
      );

      final androidPlugin = _localNotifications
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          _androidChannelId,
          _androidChannelName,
          importance: Importance.high,
        ),
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('PushMessageHandler._initLocalNotifications skipped: $e');
      }
    }
  }

  /// Processes an incoming foreground [RemoteMessage]: shows in-app banner,
  /// triggers an Android local notification, and bumps [pushReceivedTickProvider].
  Future<void> handleForegroundMessage(RemoteMessage message) async {
    final title = message.notification?.title ??
        message.data['title']?.toString() ??
        'RaahAI Update';
    final body = message.notification?.body ??
        message.data['body']?.toString() ??
        '';
    final payload = PushPayload.fromData(
      message.data,
      title: title,
      body: body,
    );

    _ref.read(pushReceivedTickProvider.notifier).state++;
    _ref.read(foregroundPushBannerProvider.notifier).state =
        ForegroundPushBanner(
      id: message.messageId ?? DateTime.now().microsecondsSinceEpoch.toString(),
      title: title,
      body: body,
      payload: payload,
    );

    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        await _localNotifications.show(
          DateTime.now().millisecondsSinceEpoch ~/ 1000,
          title,
          body,
          const NotificationDetails(
            android: AndroidNotificationDetails(
              _androidChannelId,
              _androidChannelName,
              importance: Importance.high,
              priority: Priority.high,
            ),
          ),
          payload: jsonEncode(message.data),
        );
      } catch (e) {
        if (kDebugMode) {
          debugPrint('Local notification show skipped: $e');
        }
      }
    }
  }

  /// Handles notification tap from background or terminated state.
  void handleMessageTap(RemoteMessage message) {
    unawaited(
      handleTapData(
        message.data,
        title: message.notification?.title,
        body: message.notification?.body,
      ),
    );
  }

  /// Resolves deep link from raw `data` map and navigates immediately if signed in,
  /// or queues into [pendingPushDeepLinkProvider] / [pendingPushPayloadProvider]
  /// until sign-in completes.
  Future<void> handleTapData(
    Map<String, dynamic> data, {
    String? title,
    String? body,
  }) async {
    final payload = PushPayload.fromData(data, title: title, body: body);
    final session = _ref.read(sessionControllerProvider);

    if (session.isSignedIn) {
      _ref.read(pendingPushDeepLinkProvider.notifier).state = null;
      _ref.read(pendingPushPayloadProvider.notifier).state = null;
      final route = await resolveTargetRouteForSignedInUser(payload);
      _ref.read(appRouterProvider).go(route);
    } else {
      final directRoute = resolvePushDeepLink(payload);
      if (directRoute == AppRoutes.notifications &&
          _isVolunteerTaskEvent(payload.eventType)) {
        _ref.read(pendingPushPayloadProvider.notifier).state = payload;
        _ref.read(pendingPushDeepLinkProvider.notifier).state = null;
      } else {
        _ref.read(pendingPushDeepLinkProvider.notifier).state = directRoute;
        _ref.read(pendingPushPayloadProvider.notifier).state = null;
      }
    }
  }

  /// Resolves the target route for an authenticated user, looking up `dispatch_id`
  /// via `application_id` or `ticket_id` when backend volunteer pushes omit `dispatch_id`.
  Future<String> resolveTargetRouteForSignedInUser(PushPayload payload) async {
    final direct = resolvePushDeepLink(payload);
    if (direct != AppRoutes.notifications) {
      return direct;
    }

    final role = _ref.read(sessionControllerProvider).role;
    final isVolunteerEvent = _isVolunteerTaskEvent(payload.eventType) ||
        (role == UserRole.volunteer &&
            ((payload.applicationId?.isNotEmpty ?? false) ||
                (payload.ticketId?.isNotEmpty ?? false)));

    if (!isVolunteerEvent) {
      return direct;
    }

    final resolvedDispatchId = await resolveVolunteerDispatchId(
      dispatchId: payload.dispatchId,
      applicationId: payload.applicationId,
      ticketId: payload.ticketId,
    );
    if (resolvedDispatchId != null && resolvedDispatchId.isNotEmpty) {
      return AppRoutes.volunteerTaskDetailPath(resolvedDispatchId);
    }

    // Fall back to Volunteer Tasks list rather than dead-ending on Notifications.
    return AppRoutes.volunteerTasks;
  }

  /// Looks up a volunteer task's `dispatchId` from cached tasks or the API when
  /// push/notification metadata provides `application_id` or `ticket_id` without `dispatch_id`.
  Future<String?> resolveVolunteerDispatchId({
    String? dispatchId,
    String? applicationId,
    String? ticketId,
  }) async {
    if (dispatchId != null && dispatchId.trim().isNotEmpty) {
      return dispatchId.trim();
    }

    final cachedTasks = _ref.read(volunteerHomeControllerProvider).tasks;
    final cachedMatch = _findMatchingTask(
      cachedTasks,
      applicationId: applicationId,
      ticketId: ticketId,
    );
    if (cachedMatch != null) {
      return cachedMatch.dispatchId;
    }

    if ((applicationId == null || applicationId.trim().isEmpty) &&
        (ticketId == null || ticketId.trim().isEmpty)) {
      return null;
    }

    try {
      final page = await _ref.read(volunteerTasksRepositoryProvider).listMyTasks(
            filter: const VolunteerTaskListFilter(page: 1, limit: 50),
          );
      final match = _findMatchingTask(
        page.data,
        applicationId: applicationId,
        ticketId: ticketId,
      );
      return match?.dispatchId;
    } catch (_) {
      return null;
    }
  }

  VolunteerTask? _findMatchingTask(
    List<VolunteerTask> tasks, {
    String? applicationId,
    String? ticketId,
  }) {
    final appId = applicationId?.trim();
    final ticket = ticketId?.trim();
    for (final task in tasks) {
      if (appId != null && appId.isNotEmpty && task.applicationId == appId) {
        return task;
      }
      if (ticket != null && ticket.isNotEmpty && task.ticketId == ticket) {
        return task;
      }
    }
    return null;
  }

  bool _isVolunteerTaskEvent(String? eventType) {
    final normalized = eventType?.toUpperCase().trim();
    return normalized == 'TASK_ASSIGNED_TO_VOLUNTEER' ||
        normalized == 'TASK_REOPENED_FOR_VOLUNTEER';
  }

  /// Consumes any queued deep link once the session becomes [AuthStatus.signedIn].
  Future<void> flushPendingDeepLinkIfSignedIn() async {
    if (!_ref.read(sessionControllerProvider).isSignedIn) return;

    final pendingPayload = _ref.read(pendingPushPayloadProvider);
    if (pendingPayload != null) {
      _ref.read(pendingPushPayloadProvider.notifier).state = null;
      final route = await resolveTargetRouteForSignedInUser(pendingPayload);
      _ref.read(appRouterProvider).go(route);
      return;
    }

    final pending = _ref.read(pendingPushDeepLinkProvider);
    if (pending == null || pending.isEmpty) return;

    _ref.read(pendingPushDeepLinkProvider.notifier).state = null;
    _ref.read(appRouterProvider).go(pending);
  }

  void dispose() {
    _foregroundSub?.cancel();
    _openedAppSub?.cancel();
  }
}

/// Global [PushMessageHandler] provider.
final pushMessageHandlerProvider = Provider<PushMessageHandler>((ref) {
  final handler = PushMessageHandler(
    ref: ref,
    isFirebaseReady: ref.watch(firebaseReadyProvider),
  );
  ref.onDispose(handler.dispose);
  return handler;
});

/// Initializes [PushMessageHandler] and flushes pending terminated-tap deep links
/// once session restoration finishes.
final pushDeepLinkLifecycleProvider = Provider<void>((ref) {
  final handler = ref.watch(pushMessageHandlerProvider);
  unawaited(handler.initialize());

  ref.listen<SessionState>(
    sessionControllerProvider,
    (previous, next) {
      if (next.isSignedIn) {
        unawaited(handler.flushPendingDeepLinkIfSignedIn());
      }
    },
    fireImmediately: true,
  );
});
