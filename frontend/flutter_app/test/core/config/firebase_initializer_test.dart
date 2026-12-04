import 'package:flutter_test/flutter_test.dart';
import 'package:raahai/core/config/firebase_initializer.dart';

void main() {
  group('FirebaseInitializer Tests (T3.1)', () {
    test('Skips Firebase initialization when ENABLE_FCM is false', () async {
      var called = false;
      final status = await FirebaseInitializer.initialize(
        enableFcmOverride: false,
        initializer: () async {
          called = true;
        },
      );

      expect(status, FirebaseInitStatus.disabled);
      expect(called, isFalse);
    });

    test('Initializes Firebase when ENABLE_FCM is true and configured', () async {
      var called = false;
      final status = await FirebaseInitializer.initialize(
        enableFcmOverride: true,
        initializer: () async {
          called = true;
        },
      );

      expect(status, FirebaseInitStatus.initialized);
      expect(called, isTrue);
    });

    test('Falls back gracefully to unavailable when ENABLE_FCM is true but config is missing', () async {
      final status = await FirebaseInitializer.initialize(
        enableFcmOverride: true,
        initializer: () async {
          throw StateError('Missing FirebaseOptions');
        },
      );

      expect(status, FirebaseInitStatus.unavailable);
    });
  });
}
