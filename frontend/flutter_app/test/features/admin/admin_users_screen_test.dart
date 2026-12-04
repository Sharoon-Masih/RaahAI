import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:raahai/core/network/pagination_meta.dart';
import 'package:raahai/core/theme/app_theme.dart';
import 'package:raahai/features/admin/data/admin_models.dart';
import 'package:raahai/features/admin/data/admin_repository.dart';
import 'package:raahai/features/admin/presentation/admin_users_screen.dart';
import 'package:raahai/features/auth/data/models/user_model.dart';

class FakeAdminRepository implements AdminRepository {
  List<User> mockUsers = [
    User(
      id: 'admin-1',
      fullName: 'Farhan Admin',
      email: 'admin@raahai.org',
      phone: '03001234567',
      role: UserRole.admin,
      city: 'Islamabad',
      isActive: true,
      createdAt: DateTime.now().subtract(const Duration(days: 30)),
    ),
    User(
      id: 'reception-1',
      fullName: 'Ayesha Reception',
      email: 'ayesha@raahai.org',
      phone: '03119876543',
      role: UserRole.reception,
      city: 'Karachi',
      isActive: true,
      createdAt: DateTime.now().subtract(const Duration(days: 10)),
    ),
    User(
      id: 'vol-1',
      fullName: 'Bilal Volunteer',
      email: 'bilal@gmail.com',
      phone: '03215551234',
      role: UserRole.volunteer,
      city: 'Lahore',
      isActive: false,
      createdAt: DateTime.now().subtract(const Duration(days: 5)),
    ),
  ];

  String? lastToggledUserId;
  bool? lastToggledActive;

  @override
  Future<AdminUsersPage> listUsers({
    AdminUsersFilter filter = const AdminUsersFilter(),
  }) async {
    return AdminUsersPage(
      pagination: PaginationMeta(
        page: filter.page,
        limit: filter.limit,
        totalRecords: mockUsers.length,
        totalPages: 1,
        hasNext: false,
        hasPrev: false,
      ),
      data: mockUsers,
    );
  }

  @override
  Future<User> updateUserStatus({
    required String userId,
    required bool isActive,
  }) async {
    lastToggledUserId = userId;
    lastToggledActive = isActive;
    final index = mockUsers.indexWhere((u) => u.id == userId);
    final updated = mockUsers[index].copyWith(isActive: isActive);
    mockUsers[index] = updated;
    return updated;
  }

  @override
  Future<User> createStaff(CreateStaffInput input) async {
    final newUser = User(
      id: 'new-staff-id',
      fullName: input.fullName,
      email: input.email,
      phone: input.phone,
      role: input.role,
      city: input.city,
      isActive: true,
      createdAt: DateTime.now(),
    );
    mockUsers.add(newUser);
    return newUser;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  Widget buildTestWidget({required FakeAdminRepository repo}) {
    return ProviderScope(
      overrides: [
        adminRepositoryProvider.overrideWithValue(repo),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        home: const AdminUsersScreen(),
      ),
    );
  }

  group('AdminUsersScreen Tests', () {
    testWidgets('renders header, search bar, role filters, and user cards',
        (tester) async {
      tester.view.physicalSize = const Size(900, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final fakeRepo = FakeAdminRepository();

      await tester.pumpWidget(buildTestWidget(repo: fakeRepo));
      await tester.pumpAndSettle();

      expect(find.text('Users & Staff'), findsOneWidget);
      expect(find.text('New Staff'), findsOneWidget);
      expect(find.text('All Roles'), findsOneWidget);
      expect(find.text('Reception'), findsAtLeastNWidgets(1));
      expect(find.text('Admin'), findsAtLeastNWidgets(1));
      expect(find.text('Volunteer'), findsAtLeastNWidgets(1));
      expect(find.text('Applicant'), findsAtLeastNWidgets(1));

      // Check users rendered
      expect(find.text('Farhan Admin'), findsOneWidget);
      expect(find.text('Ayesha Reception'), findsOneWidget);
      expect(find.text('Bilal Volunteer'), findsOneWidget);

      // Check status pills
      expect(find.text('Active'), findsNWidgets(3)); // 1 filter chip + 2 active user cards
      expect(find.text('Deactivated'), findsNWidgets(2)); // 1 filter chip + 1 inactive user card
    });

    testWidgets('shows confirmation dialog on toggling user status',
        (tester) async {
      tester.view.physicalSize = const Size(900, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final fakeRepo = FakeAdminRepository();

      await tester.pumpWidget(buildTestWidget(repo: fakeRepo));
      await tester.pumpAndSettle();

      // Find the switches
      final switches = find.byType(Switch);
      expect(switches, findsNWidgets(3));

      // Tap the first switch (Farhan Admin is active -> deactivate)
      await tester.tap(switches.first);
      await tester.pumpAndSettle();

      // Verify confirmation dialog appeared
      expect(find.text('Deactivate User Account'), findsOneWidget);
      expect(
        find.textContaining('Are you sure you want to deactivate Farhan Admin?'),
        findsOneWidget,
      );
      expect(find.text('Deactivate'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);

      // Confirm deactivation
      await tester.tap(find.text('Deactivate'));
      await tester.pumpAndSettle();

      expect(fakeRepo.lastToggledUserId, equals('admin-1'));
      expect(fakeRepo.lastToggledActive, isFalse);
    });
  });
}
