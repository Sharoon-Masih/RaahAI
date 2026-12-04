import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:raahai/core/theme/app_theme.dart';
import 'package:raahai/features/reception/data/models/volunteer_models.dart';
import 'package:raahai/features/reception/data/volunteers_repository.dart';
import 'package:raahai/features/reception/presentation/create_volunteer_screen.dart';

class FakeCreateVolunteersRepository implements VolunteersRepository {
  CreateVolunteerInput? lastCreatedInput;

  @override
  Future<Volunteer> createVolunteer(CreateVolunteerInput input) async {
    lastCreatedInput = input;
    return Volunteer(
      id: 'new-vol-id',
      fullName: input.fullName,
      phone: input.phone,
      email: input.email,
      city: input.city,
      area: input.area,
      skills: input.skills,
      isAvailable: input.isAvailable,
      userId: input.password != null ? 'new-user-id' : null,
      createdAt: DateTime.now(),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  Widget buildTestWidget({required FakeCreateVolunteersRepository repo}) {
    return ProviderScope(
      overrides: [
        volunteersRepositoryProvider.overrideWithValue(repo),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        home: const CreateVolunteerScreen(),
      ),
    );
  }

  group('CreateVolunteerScreen Tests', () {
    testWidgets('renders all input fields, skills chips, and register button',
        (tester) async {
      final fakeRepo = FakeCreateVolunteersRepository();

      await tester.pumpWidget(buildTestWidget(repo: fakeRepo));
      await tester.pumpAndSettle();

      expect(find.text('Register Field Volunteer'), findsOneWidget);
      expect(find.text('Field Personnel Onboarding'), findsOneWidget);
      expect(find.text('Personal & Contact Details'), findsOneWidget);
      expect(find.text('Operational Location'), findsOneWidget);
      expect(find.text('Skills & Relief Capabilities'), findsOneWidget);
      expect(find.text('Register Volunteer'), findsOneWidget);

      // Check skill chips
      expect(find.text('First Aid'), findsOneWidget);
      expect(find.text('Food Distribution'), findsOneWidget);
      expect(find.text('Flood Rescue'), findsOneWidget);
    });

    testWidgets('validates required fields on empty submit', (tester) async {
      tester.view.physicalSize = const Size(900, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final fakeRepo = FakeCreateVolunteersRepository();

      await tester.pumpWidget(buildTestWidget(repo: fakeRepo));
      await tester.pumpAndSettle();

      // Tap Register Volunteer without filling fields
      await tester.ensureVisible(find.text('Register Volunteer'));
      await tester.pump();
      await tester.tap(find.text('Register Volunteer'));
      await tester.pumpAndSettle();

      expect(find.text('Enter a valid name (at least 2 characters)'),
          findsOneWidget);
      expect(find.text('Enter a valid phone number'), findsOneWidget);
      expect(fakeRepo.lastCreatedInput, isNull);
    });
  });
}
