import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:raahai/core/theme/app_theme.dart';
import 'package:raahai/core/widgets/ai_card.dart';
import 'package:raahai/core/widgets/app_button.dart';
import 'package:raahai/core/widgets/case_card.dart';
import 'package:raahai/core/widgets/empty_state.dart';
import 'package:raahai/core/widgets/error_state.dart';
import 'package:raahai/core/widgets/severity_badge.dart';
import 'package:raahai/core/widgets/status_chip.dart';
import 'package:raahai/features/dev/gallery_screen.dart';

void main() {
  Widget wrap(Widget child, {ThemeData? theme}) {
    return ProviderScope(
      child: MaterialApp(
        theme: theme ?? AppTheme.light,
        darkTheme: AppTheme.dark,
        home: Scaffold(body: child),
      ),
    );
  }

  group('Shared Component Library Tests', () {
    testWidgets('StatusChip always displays both icon and text', (tester) async {
      await tester.pumpWidget(wrap(const StatusChip(status: 'APPROVED')));
      expect(find.text('Approved'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle_outline_rounded), findsOneWidget);
    });

    testWidgets('SeverityBadge displays level icon and label', (tester) async {
      await tester.pumpWidget(wrap(const SeverityBadge(severity: 'CRITICAL')));
      expect(find.text('CRITICAL'), findsOneWidget);
      expect(find.byIcon(Icons.local_fire_department_rounded), findsOneWidget);
    });

    testWidgets('CaseCard shows ticketId, summary and status', (tester) async {
      await tester.pumpWidget(
        wrap(
          CaseCard(
            ticketId: 'RAAH-1001',
            crisisType: 'food',
            status: 'SUBMITTED',
            date: DateTime(2026, 12, 2),
            summary: 'Need ration support',
            severity: 'HIGH',
          ),
        ),
      );
      expect(find.text('RAAH-1001'), findsOneWidget);
      expect(find.text('Need ration support'), findsOneWidget);
      expect(find.text('Received'), findsOneWidget);
      expect(find.text('HIGH'), findsOneWidget);
    });

    testWidgets('EmptyState and ErrorState render actions', (tester) async {
      var retried = false;
      await tester.pumpWidget(
        wrap(
          ErrorState(
            message: 'Network failure',
            onRetry: () => retried = true,
          ),
        ),
      );
      expect(find.text('Network failure'), findsOneWidget);
      await tester.tap(find.text('Try Again'));
      expect(retried, isTrue);

      await tester.pumpWidget(
        wrap(
          const EmptyState(
            title: 'Empty List',
            message: 'Nothing here',
          ),
        ),
      );
      expect(find.text('Empty List'), findsOneWidget);
    });

    testWidgets('AICard renders AI label and AppButton loading state', (tester) async {
      await tester.pumpWidget(
        wrap(
          const Column(
            children: [
              AICard(child: Text('AI body')),
              AppButton(text: 'Saving', isLoading: true),
            ],
          ),
        ),
      );
      expect(find.text('AI Suggestion'), findsOneWidget);
      expect(find.text('AI body'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });

    testWidgets('GalleryScreen renders in light and dark themes', (tester) async {
      await tester.pumpWidget(wrap(const GalleryScreen(), theme: AppTheme.light));
      await tester.pump();
      expect(find.text('Design System & Component Gallery'), findsOneWidget);

      await tester.pumpWidget(wrap(const GalleryScreen(), theme: AppTheme.dark));
      await tester.pump();
      expect(find.text('Design System & Component Gallery'), findsOneWidget);
    });
  });
}
