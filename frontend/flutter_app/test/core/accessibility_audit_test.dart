import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:raahai/core/widgets/app_button.dart';
import 'package:raahai/core/widgets/severity_badge.dart';
import 'package:raahai/core/widgets/status_chip.dart';
import 'package:raahai/core/widgets/notification_bell.dart';
import 'package:raahai/core/theme/app_theme.dart';

void main() {
  group('Accessibility & Semantics Audit Tests', () {
    testWidgets('AppButton has button semantic and communicates loading label', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: AppButton(
              text: 'Submit Application',
              isLoading: true,
              onPressed: () {},
            ),
          ),
        ),
      );

      final semantics = tester.getSemantics(find.byType(AppButton));
      expect(semantics.label, contains('Submit Application, loading'));
    });

    testWidgets('SeverityBadge provides explicit non-color semantic announcement', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(
            body: SeverityBadge(severity: 'CRITICAL'),
          ),
        ),
      );

      final semantics = tester.getSemantics(find.byType(SeverityBadge));
      expect(semantics.label, contains('Severity: CRITICAL'));
    });

    testWidgets('StatusChip provides explicit status announcement', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(
            body: StatusChip(status: 'dispatched', applicantFacing: true),
          ),
        ),
      );

      final semantics = tester.getSemantics(find.byType(StatusChip));
      expect(semantics.label, contains('Status:'));
    });

    testWidgets('NotificationBell announces unread count clearly to screen readers', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: NotificationBell(
              unreadCount: 5,
              onPressed: () {},
            ),
          ),
        ),
      );

      final semantics = tester.getSemantics(find.byType(NotificationBell));
      expect(semantics.label, contains('Notifications, 5 unread'));
    });

    testWidgets('Text scaling up to 200% does not break layout', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: const MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(2.0)),
            child: Scaffold(
              body: Column(
                children: [
                  StatusChip(status: 'approved', applicantFacing: true),
                  SizedBox(height: 12),
                  SeverityBadge(severity: 'HIGH'),
                ],
              ),
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
    });
  });
}
