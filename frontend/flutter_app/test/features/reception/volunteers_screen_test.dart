import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:raahai/core/network/pagination_meta.dart';
import 'package:raahai/core/theme/app_theme.dart';
import 'package:raahai/features/reception/data/models/volunteer_models.dart';
import 'package:raahai/features/reception/data/volunteers_repository.dart';
import 'package:raahai/features/reception/presentation/volunteers_screen.dart';

class FakeVolunteersRepository implements VolunteersRepository {
  String? lastSearch;
  String? lastCity;
  bool? lastAvailable;

  final List<Volunteer> sampleVolunteers = [
    const Volunteer(
      id: 'vol-uuid-1',
      fullName: 'Tariq Mehmood',
      phone: '+923001112233',
      city: 'Karachi',
      area: 'Saddar',
      skills: ['Driving', 'First Aid'],
      isAvailable: true,
      activeAssignmentsCount: 1,
      userId: 'user-vol-1',
    ),
    const Volunteer(
      id: 'vol-uuid-2',
      fullName: 'Ayesha Bibi',
      phone: '+923004445566',
      city: 'Lahore',
      area: 'Gulberg',
      skills: ['Medical Relief'],
      isAvailable: false,
      activeAssignmentsCount: 3,
    ),
  ];

  @override
  Future<VolunteerListPage> listVolunteers({
    String? city,
    bool? available,
    String? search,
    int page = 1,
    int limit = 20,
  }) async {
    lastCity = city;
    lastAvailable = available;
    lastSearch = search;

    var filtered = sampleVolunteers;
    if (available != null) {
      filtered = filtered.where((v) => v.isAvailable == available).toList();
    }
    if (city != null && city.isNotEmpty) {
      filtered = filtered.where((v) => v.city == city).toList();
    }
    if (search != null && search.isNotEmpty) {
      filtered = filtered
          .where((v) =>
              v.fullName.toLowerCase().contains(search.toLowerCase()) ||
              v.phone.contains(search))
          .toList();
    }

    return VolunteerListPage(
      pagination: PaginationMeta(
        page: page,
        limit: limit,
        totalRecords: filtered.length,
        totalPages: 1,
        hasNext: false,
        hasPrev: false,
      ),
      data: filtered,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  Widget buildTestWidget({required FakeVolunteersRepository repo}) {
    return ProviderScope(
      overrides: [
        volunteersRepositoryProvider.overrideWithValue(repo),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        home: const VolunteersScreen(),
      ),
    );
  }

  group('VolunteersScreen Tests', () {
    testWidgets('renders directory header, stat tiles, filters, and cards',
        (tester) async {
      final fakeRepo = FakeVolunteersRepository();

      await tester.pumpWidget(buildTestWidget(repo: fakeRepo));
      await tester.pumpAndSettle();

      expect(find.text('Volunteers Directory'), findsOneWidget);
      expect(find.text('Add Volunteer'), findsOneWidget);

      // Stat tiles
      expect(find.text('Total Volunteers'), findsOneWidget);
      expect(find.text('Available Now'), findsOneWidget);
      expect(find.text('Active Missions'), findsOneWidget);

      // Filter chips
      expect(find.text('All Status'), findsOneWidget);
      expect(find.text('Available Only'), findsOneWidget);
      expect(find.text('On Mission / Busy'), findsOneWidget);

      // Volunteer cards
      expect(find.text('Tariq Mehmood'), findsOneWidget);
      expect(find.text('Ayesha Bibi'), findsOneWidget);
      expect(find.text('Portal User'), findsOneWidget);
    });

    testWidgets('filters list by availability chip', (tester) async {
      tester.view.physicalSize = const Size(900, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final fakeRepo = FakeVolunteersRepository();

      await tester.pumpWidget(buildTestWidget(repo: fakeRepo));
      await tester.pumpAndSettle();

      // Tap Available Only chip
      await tester.tap(find.text('Available Only'));
      await tester.pumpAndSettle();

      expect(fakeRepo.lastAvailable, isTrue);
      expect(find.text('Tariq Mehmood'), findsOneWidget);
      expect(find.text('Ayesha Bibi'), findsNothing);
    });

    testWidgets('shows empty state when no volunteers match', (tester) async {
      tester.view.physicalSize = const Size(900, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final fakeRepo = FakeVolunteersRepository();

      await tester.pumpWidget(buildTestWidget(repo: fakeRepo));
      await tester.pumpAndSettle();

      // Enter search with no matches
      await tester.enterText(find.byType(TextField), 'NonExistentNameXYZ');
      // SearchBarField debounces 350ms, then VolunteersController debounces 350ms
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(find.text('No Volunteers Found'), findsOneWidget);
      expect(find.text('Reset Filters'), findsOneWidget);
    });
  });
}
