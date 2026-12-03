import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:raahai/core/theme/app_theme.dart';
import 'package:raahai/core/widgets/role_shells.dart';

void main() {
  Widget buildResponsiveTest({
    required double width,
    required Widget child,
  }) {
    return MaterialApp(
      theme: AppTheme.light,
      home: MediaQuery(
        data: MediaQueryData(size: Size(width, 800)),
        child: child,
      ),
    );
  }

  group('Role Shells Destinations & Responsive Sizing (T1.5)', () {
    testWidgets('Applicant floating pill shows Home, Apply, My cases, Alerts, Profile at 360, 768, 1280', (tester) async {
      final destinations = destinationsForRole(ShellRole.applicant);
      for (final width in [360.0, 768.0, 1280.0]) {
        await tester.pumpWidget(
          buildResponsiveTest(
            width: width,
            child: FloatingPillShell(
              destinations: destinations,
              selectedIndex: 0,
              onSelectDestination: (_) {},
              unreadAlertsCount: 2,
              child: const Scaffold(body: Center(child: Text('Body'))),
            ),
          ),
        );
        expect(find.text('Home'), findsOneWidget);
        expect(find.text('Apply'), findsOneWidget);
        expect(find.text('My cases'), findsOneWidget);
        expect(find.text('Alerts'), findsOneWidget);
        expect(find.text('Profile'), findsOneWidget);
      }
    });

    testWidgets('Volunteer floating pill shows Home, Tasks, Alerts, Profile at 360, 768, 1280', (tester) async {
      final destinations = destinationsForRole(ShellRole.volunteer);
      for (final width in [360.0, 768.0, 1280.0]) {
        await tester.pumpWidget(
          buildResponsiveTest(
            width: width,
            child: FloatingPillShell(
              destinations: destinations,
              selectedIndex: 1,
              onSelectDestination: (_) {},
              child: const Scaffold(body: Center(child: Text('Body'))),
            ),
          ),
        );
        expect(find.text('Home'), findsOneWidget);
        expect(find.text('Tasks'), findsOneWidget);
        expect(find.text('Alerts'), findsOneWidget);
        expect(find.text('Profile'), findsOneWidget);
      }
    });

    testWidgets('Reception adaptive shell switches bottom nav (360) -> rail (768) -> sidebar (1280)', (tester) async {
      final destinations = destinationsForRole(ShellRole.reception);

      // 360px -> NavigationBar
      await tester.pumpWidget(
        buildResponsiveTest(
          width: 360,
          child: AdaptiveStaffShell(
            role: ShellRole.reception,
            destinations: destinations,
            selectedIndex: 0,
            onSelectDestination: (_) {},
            child: const Center(child: Text('Content')),
          ),
        ),
      );
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.byType(NavigationRail), findsNothing);
      expect(find.text('Users'), findsNothing);

      // 768px -> NavigationRail
      await tester.pumpWidget(
        buildResponsiveTest(
          width: 768,
          child: AdaptiveStaffShell(
            role: ShellRole.reception,
            destinations: destinations,
            selectedIndex: 1,
            onSelectDestination: (_) {},
            child: const Center(child: Text('Content')),
          ),
        ),
      );
      expect(find.byType(NavigationRail), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);

      // 1280px -> Expanded Sidebar
      await tester.pumpWidget(
        buildResponsiveTest(
          width: 1280,
          child: AdaptiveStaffShell(
            role: ShellRole.reception,
            destinations: destinations,
            selectedIndex: 0,
            onSelectDestination: (_) {},
            child: const Center(child: Text('Content')),
          ),
        ),
      );
      expect(find.text('Reception Desk'), findsOneWidget);
      expect(find.byType(NavigationRail), findsNothing);
      expect(find.byType(NavigationBar), findsNothing);
      expect(find.text('Dashboard'), findsOneWidget);
      expect(find.text('Cases'), findsOneWidget);
      expect(find.text('Volunteers'), findsOneWidget);
      expect(find.text('Alerts'), findsOneWidget);
      expect(find.text('Profile'), findsOneWidget);
    });

    testWidgets('Admin adaptive shell includes Users item at 360, 768, and 1280', (tester) async {
      final destinations = destinationsForRole(ShellRole.admin);
      for (final width in [360.0, 768.0, 1280.0]) {
        await tester.pumpWidget(
          buildResponsiveTest(
            width: width,
            child: AdaptiveStaffShell(
              role: ShellRole.admin,
              destinations: destinations,
              selectedIndex: 3,
              onSelectDestination: (_) {},
              child: const Center(child: Text('Admin Content')),
            ),
          ),
        );
        expect(find.text('Users'), findsOneWidget);
      }
      expect(find.text('Admin Console'), findsOneWidget);
    });
  });
}
