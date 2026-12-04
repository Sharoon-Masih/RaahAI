import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:raahai/core/theme/app_colors.dart';
import 'package:raahai/core/theme/app_theme.dart';
import 'package:raahai/core/theme/app_theme_extension.dart';
import 'package:raahai/core/theme/theme_mode_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AppTheme & Tokens Tests', () {
    testWidgets('Light theme has correct primary and extension tokens', (tester) async {
      final theme = AppTheme.light;
      expect(theme.brightness, Brightness.light);
      expect(theme.colorScheme.primary, AppColors.primaryLight);

      final ext = theme.extension<AppThemeExtension>();
      expect(ext, isNotNull);
      expect(ext!.statusSubmitted, AppColors.infoLight);
      expect(ext.statusAiProcessing, AppColors.aiLight);
      expect(ext.severityCritical, AppColors.severityCritical);
      expect(ext.severityLow, AppColors.severityLow);
    });

    testWidgets('Dark theme has correct primary and extension tokens', (tester) async {
      final theme = AppTheme.dark;
      expect(theme.brightness, Brightness.dark);
      expect(theme.colorScheme.primary, AppColors.primaryDark);

      final ext = theme.extension<AppThemeExtension>();
      expect(ext, isNotNull);
      expect(ext!.statusSubmitted, AppColors.infoDark);
      expect(ext.statusAiProcessing, AppColors.aiDark);
      expect(ext.severityCritical, AppColors.severityCritical);
    });

    test('AppThemeExtension status and severity mapping works', () {
      const ext = AppThemeExtension.light;
      expect(ext.getStatusLabel('SUBMITTED'), 'Received');
      expect(ext.getStatusLabel('SUBMITTED', applicantFacing: false), 'Submitted');
      expect(ext.getStatusColor('SUBMITTED'), AppColors.infoLight);
      expect(ext.getStatusIcon('SUBMITTED'), Icons.inbox_outlined);

      expect(ext.getStatusLabel('AI_PROCESSING'), 'Being reviewed by AI');
      expect(ext.getStatusIcon('AI_PROCESSING'), Icons.auto_awesome);

      expect(ext.getSeverityColor('CRITICAL'), AppColors.severityCritical);
      expect(ext.getSeverityColor('LOW'), AppColors.severityLow);
    });
  });

  group('ThemeModeNotifier Tests', () {
    test('Defaults to system and toggles between light and dark', () async {
      SharedPreferences.setMockInitialValues({});
      final notifier = ThemeModeNotifier();

      expect(notifier.state, ThemeMode.system);

      await notifier.setThemeMode(ThemeMode.light);
      expect(notifier.state, ThemeMode.light);

      await notifier.toggleTheme();
      expect(notifier.state, ThemeMode.dark);

      await notifier.toggleTheme();
      expect(notifier.state, ThemeMode.light);
    });

    test('Persists mode to SharedPreferences', () async {
      SharedPreferences.setMockInitialValues({});
      final notifier = ThemeModeNotifier();

      await notifier.setThemeMode(ThemeMode.dark);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('raahai_theme_mode'), 'dark');
    });
  });
}
