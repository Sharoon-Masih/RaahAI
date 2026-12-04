import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:raahai/core/theme/app_theme.dart';
import 'package:raahai/features/admin/data/admin_models.dart';
import 'package:raahai/features/admin/data/admin_repository.dart';
import 'package:raahai/features/admin/presentation/create_staff_screen.dart';
import 'package:raahai/features/auth/data/models/user_model.dart';

class FakeCreateStaffRepository implements AdminRepository {
  CreateStaffInput? lastSubmittedInput;

  @override
  Future<User> createStaff(CreateStaffInput input) async {
    lastSubmittedInput = input;
    return User(
      id: 'staff-99',
      fullName: input.fullName,
      email: input.email,
      phone: input.phone,
      role: input.role,
      city: input.city,
      isActive: true,
      createdAt: DateTime.now(),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  Widget buildTestWidget({required FakeCreateStaffRepository repo}) {
    return ProviderScope(
      overrides: [
        adminRepositoryProvider.overrideWithValue(repo),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        home: const CreateStaffScreen(),
      ),
    );
  }

  group('CreateStaffScreen Tests', () {
    testWidgets('renders all fields, role choices, and submit button',
        (tester) async {
      final fakeRepo = FakeCreateStaffRepository();

      await tester.pumpWidget(buildTestWidget(repo: fakeRepo));
      await tester.pumpAndSettle();

      expect(find.text('New Staff Account'), findsOneWidget);
      expect(find.text('Provision Staff Credentials'), findsOneWidget);
      expect(find.text('Receptionist'), findsOneWidget);
      expect(find.text('Administrator'), findsOneWidget);
      expect(find.text('Personal Information'), findsOneWidget);
      expect(find.text('Security Credentials'), findsOneWidget);
      expect(find.text('Create Staff Account'), findsOneWidget);
    });

    testWidgets('validates required fields on empty submit', (tester) async {
      tester.view.physicalSize = const Size(900, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final fakeRepo = FakeCreateStaffRepository();

      await tester.pumpWidget(buildTestWidget(repo: fakeRepo));
      await tester.pumpAndSettle();

      // Tap submit without filling fields
      await tester.tap(find.text('Create Staff Account'));
      await tester.pumpAndSettle();

      expect(
        find.text('Full name is required (at least 2 characters).'),
        findsOneWidget,
      );
      expect(
        find.text('Password must be at least 6 characters.'),
        findsOneWidget,
      );
      expect(fakeRepo.lastSubmittedInput, isNull);
    });
  });
}
