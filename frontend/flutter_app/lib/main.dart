import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_plugins/url_strategy.dart';

import 'core/config/firebase_initializer.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_mode_controller.dart';
import 'features/notifications/application/notifications_controller.dart';
import 'features/notifications/application/push_message_handler.dart';
import 'features/notifications/application/push_service.dart';
import 'features/notifications/presentation/in_app_push_banner.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  usePathUrlStrategy();

  final firebaseStatus = await FirebaseInitializer.initialize();

  runApp(
    ProviderScope(
      overrides: [
        firebaseReadyProvider.overrideWith(
          (_) => firebaseStatus == FirebaseInitStatus.initialized,
        ),
      ],
      child: const RaahAiApp(),
    ),
  );
}

class RaahAiApp extends ConsumerStatefulWidget {
  const RaahAiApp({super.key});

  @override
  ConsumerState<RaahAiApp> createState() => _RaahAiAppState();
}

class _RaahAiAppState extends ConsumerState<RaahAiApp> {
  late final AppLifecycleListener _lifecycleListener;

  @override
  void initState() {
    super.initState();
    _lifecycleListener = AppLifecycleListener(
      onResume: () {
        ref.read(notificationsControllerProvider.notifier).refresh();
      },
    );
  }

  @override
  void dispose() {
    _lifecycleListener.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeProvider);
    final router = ref.watch(appRouterProvider);
    ref.watch(pushSessionLifecycleProvider);
    ref.watch(pushDeepLinkLifecycleProvider);

    return MaterialApp.router(
      title: 'RaahAI',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeMode,
      routerConfig: router,
      builder: (context, child) {
        return InAppPushBannerHost(
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
  }
}
