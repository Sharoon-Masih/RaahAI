import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:raahai/core/widgets/role_shells.dart';
import 'package:raahai/core/widgets/stat_tile.dart';
import 'package:raahai/core/theme/app_theme.dart';

void main() {
  group('Responsive Viewport Audit Tests', () {
    const mobile360 = Size(360, 640);
    const tablet768 = Size(768, 1024);
    const desktop1280 = Size(1280, 800);

    testWidgets('AdaptiveStaffShell renders Mobile bottom nav at 360px without overflow', (tester) async {
      tester.view.physicalSize = mobile360;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: AdaptiveStaffShell(
            role: ShellRole.reception,
            destinations: destinationsForRole(ShellRole.reception),
            selectedIndex: 0,
            onSelectDestination: (_) {},
            child: const Scaffold(body: Center(child: Text('Content'))),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.byType(NavigationRail), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('AdaptiveStaffShell renders Tablet navigation rail at 768px without overflow', (tester) async {
      tester.view.physicalSize = tablet768;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: AdaptiveStaffShell(
            role: ShellRole.reception,
            destinations: destinationsForRole(ShellRole.reception),
            selectedIndex: 0,
            onSelectDestination: (_) {},
            child: const Scaffold(body: Center(child: Text('Content'))),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(NavigationRail), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('AdaptiveStaffShell renders Desktop sidebar at 1280px without overflow', (tester) async {
      tester.view.physicalSize = desktop1280;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: AdaptiveStaffShell(
            role: ShellRole.admin,
            destinations: destinationsForRole(ShellRole.admin),
            selectedIndex: 0,
            onSelectDestination: (_) {},
            child: const Scaffold(body: Center(child: Text('Content'))),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Admin Console'), findsOneWidget);
      expect(find.byType(NavigationRail), findsNothing);
      expect(find.byType(NavigationBar), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('FloatingPillShell renders cleanly on 360px mobile without overflow', (tester) async {
      tester.view.physicalSize = mobile360;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: FloatingPillShell(
            destinations: destinationsForRole(ShellRole.applicant),
            selectedIndex: 0,
            onSelectDestination: (_) {},
            child: const Scaffold(body: Center(child: Text('Applicant Home'))),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Applicant Home'), findsOneWidget);
      expect(find.text('Home'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('StatTile renders on narrow widths without RenderFlex overflow', (tester) async {
      tester.view.physicalSize = const Size(160, 200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(
            body: SizedBox(
              width: 150,
              child: StatTile(
                title: 'Active Dispatch Cases',
                count: 124,
                icon: Icons.local_shipping_outlined,
                trendLabel: '+12%',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Active Dispatch Cases'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
