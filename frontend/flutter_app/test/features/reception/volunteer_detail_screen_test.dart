import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:raahai/core/theme/app_theme.dart';
import 'package:raahai/features/reception/data/models/volunteer_models.dart';
import 'package:raahai/features/reception/data/volunteers_repository.dart';
import 'package:raahai/features/reception/presentation/volunteer_detail_screen.dart';

class FakeDetailVolunteersRepository implements VolunteersRepository {
  bool getVolunteerThrows = false;
  UpdateVolunteerInput? lastUpdateInput;

  Volunteer currentVolunteer = Volunteer(
    id: 'vol-test-123',
    fullName: 'Kamran Akmal',
    phone: '+923009988776',
    email: 'kamran@example.com',
    city: 'Peshawar',
    area: 'Hayatabad',
    skills: ['First Aid', 'Emergency Driving'],
    isAvailable: true,
    activeAssignmentsCount: 0,
    userId: null,
    createdAt: DateTime(2026, 1, 15),
  );

  @override
  Future<Volunteer> getVolunteer(String volunteerId) async {
    if (getVolunteerThrows) {
      throw Exception('Server error loading volunteer');
    }
    return currentVolunteer;
  }

  @override
  Future<Volunteer> updateVolunteer(
    String volunteerId,
    UpdateVolunteerInput input,
  ) async {
    lastUpdateInput = input;
    currentVolunteer = Volunteer(
      id: currentVolunteer.id,
      fullName: input.fullName ?? currentVolunteer.fullName,
      phone: input.phone ?? currentVolunteer.phone,
      email: input.email ?? currentVolunteer.email,
      city: input.city ?? currentVolunteer.city,
      area: input.area ?? currentVolunteer.area,
      skills: input.skills ?? currentVolunteer.skills,
      isAvailable: input.isAvailable ?? currentVolunteer.isAvailable,
      activeAssignmentsCount: currentVolunteer.activeAssignmentsCount,
      userId: currentVolunteer.userId,
      createdAt: currentVolunteer.createdAt,
    );
    return currentVolunteer;
  }

  @override
  Future<Volunteer> createVolunteerAccount(
    String volunteerId,
    CreateVolunteerAccountInput input,
  ) async {
    currentVolunteer = Volunteer(
      id: currentVolunteer.id,
      fullName: currentVolunteer.fullName,
      phone: currentVolunteer.phone,
      email: currentVolunteer.email,
      city: currentVolunteer.city,
      area: currentVolunteer.area,
      skills: currentVolunteer.skills,
      isAvailable: currentVolunteer.isAvailable,
      activeAssignmentsCount: currentVolunteer.activeAssignmentsCount,
      userId: 'newly-created-user-id',
      createdAt: currentVolunteer.createdAt,
    );
    return currentVolunteer;
  }

  @override
  Future<Map<String, dynamic>> deleteVolunteer(String volunteerId) async {
    return {'status': 'deleted'};
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  Widget buildTestWidget({
    required FakeDetailVolunteersRepository repo,
    String volunteerId = 'vol-test-123',
  }) {
    return ProviderScope(
      overrides: [
        volunteersRepositoryProvider.overrideWithValue(repo),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        home: VolunteerDetailScreen(volunteerId: volunteerId),
      ),
    );
  }

  group('VolunteerDetailScreen Tests', () {
    testWidgets('renders volunteer profile dossier and details',
        (tester) async {
      final fakeRepo = FakeDetailVolunteersRepository();

      await tester.pumpWidget(buildTestWidget(repo: fakeRepo));
      await tester.pumpAndSettle();

      expect(find.text('Kamran Akmal'), findsWidgets);
      expect(find.text('Peshawar • Hayatabad'), findsOneWidget);
      expect(find.text('Available Now'), findsOneWidget);
      expect(find.text('Current Field Missions & Workload'), findsOneWidget);
      expect(find.text('Contact Information'), findsOneWidget);
      expect(find.text('Skills & Relief Capabilities'), findsOneWidget);
      expect(find.text('First Aid'), findsOneWidget);
      expect(find.text('Emergency Driving'), findsOneWidget);
      expect(find.text('Mobile App Access & Credentials'), findsOneWidget);
      expect(find.text('Provision Login Account'), findsOneWidget);
    });

    testWidgets('toggles availability when Set as Unavailable is tapped',
        (tester) async {
      final fakeRepo = FakeDetailVolunteersRepository();

      await tester.pumpWidget(buildTestWidget(repo: fakeRepo));
      await tester.pumpAndSettle();

      expect(find.text('Set as Unavailable'), findsOneWidget);
      await tester.tap(find.text('Set as Unavailable'));
      await tester.pumpAndSettle();

      expect(fakeRepo.lastUpdateInput?.isAvailable, isFalse);
    });

    testWidgets('displays error state when repository throws', (tester) async {
      tester.view.physicalSize = const Size(900, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final fakeRepo = FakeDetailVolunteersRepository()..getVolunteerThrows = true;

      await tester.pumpWidget(buildTestWidget(repo: fakeRepo));
      await tester.pumpAndSettle();

      expect(find.text('Failed to load volunteer: Exception: Server error loading volunteer'),
          findsOneWidget);
    });
  });
}
