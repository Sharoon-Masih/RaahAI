import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_config.dart';

/// Outcome of Firebase bootstrap during app startup.
enum FirebaseInitStatus {
  disabled,
  initialized,
  unavailable,
}

/// Tracks whether Firebase initialized successfully (true only when `ENABLE_FCM=true`
/// and platform Firebase config is valid).
final firebaseReadyProvider = StateProvider<bool>((ref) => false);

/// Initializes Firebase strictly behind the `--dart-define=ENABLE_FCM=true` flag.
/// When disabled or when platform config files are not yet supplied, the app
/// continues running cleanly without crashing.
class FirebaseInitializer {
  const FirebaseInitializer._();

  static Future<FirebaseInitStatus> initialize({
    bool? enableFcmOverride,
    Future<void> Function()? initializer,
  }) async {
    final enabled = enableFcmOverride ?? AppConfig.enableFcm;
    if (!enabled) {
      return FirebaseInitStatus.disabled;
    }

    try {
      if (initializer != null) {
        await initializer();
      } else {
        await Firebase.initializeApp();
      }
      return FirebaseInitStatus.initialized;
    } catch (e) {
      if (kDebugMode) {
        debugPrint(
          'FirebaseInitializer: ENABLE_FCM=true but Firebase is not configured ($e). Continuing without push.',
        );
      }
      return FirebaseInitStatus.unavailable;
    }
  }
}
