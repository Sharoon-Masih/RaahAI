import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/app_exception.dart';
import '../data/models/volunteer_models.dart';
import '../data/volunteers_repository.dart';

/// State of the volunteers directory screen.
@immutable
class VolunteersState {
  const VolunteersState({
    this.isLoading = false,
    this.isFetchingMore = false,
    this.volunteers = const [],
    this.totalRecords = 0,
    this.page = 1,
    this.hasNext = false,
    this.searchQuery = '',
    this.selectedCity,
    this.selectedAvailability,
    this.errorMessage,
  });

  final bool isLoading;
  final bool isFetchingMore;
  final List<Volunteer> volunteers;
  final int totalRecords;
  final int page;
  final bool hasNext;
  final String searchQuery;
  final String? selectedCity;
  final bool? selectedAvailability;
  final String? errorMessage;

  int get availableCount =>
      volunteers.where((v) => v.isAvailable).length;

  int get busyCount =>
      volunteers.where((v) => !v.isAvailable).length;

  int get totalActiveMissions =>
      volunteers.fold(0, (sum, v) => sum + v.activeAssignmentsCount);

  VolunteersState copyWith({
    bool? isLoading,
    bool? isFetchingMore,
    List<Volunteer>? volunteers,
    int? totalRecords,
    int? page,
    bool? hasNext,
    String? searchQuery,
    String? selectedCity,
    bool clearCity = false,
    bool? selectedAvailability,
    bool clearAvailability = false,
    String? errorMessage,
    bool clearError = false,
  }) {
    return VolunteersState(
      isLoading: isLoading ?? this.isLoading,
      isFetchingMore: isFetchingMore ?? this.isFetchingMore,
      volunteers: volunteers ?? this.volunteers,
      totalRecords: totalRecords ?? this.totalRecords,
      page: page ?? this.page,
      hasNext: hasNext ?? this.hasNext,
      searchQuery: searchQuery ?? this.searchQuery,
      selectedCity: clearCity ? null : (selectedCity ?? this.selectedCity),
      selectedAvailability: clearAvailability
          ? null
          : (selectedAvailability ?? this.selectedAvailability),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// Provides [VolunteersController].
final volunteersControllerProvider =
    AutoDisposeNotifierProvider<VolunteersController, VolunteersState>(
  VolunteersController.new,
);

/// Controller managing the volunteers directory, search, and pagination.
class VolunteersController extends AutoDisposeNotifier<VolunteersState> {
  Timer? _debounceTimer;

  @override
  VolunteersState build() {
    ref.onDispose(() => _debounceTimer?.cancel());
    // Auto load on initialization
    Future.microtask(() => loadInitial());
    return const VolunteersState(isLoading: true);
  }

  /// Loads the first page of volunteers with current filters.
  Future<void> loadInitial() async {
    state = state.copyWith(isLoading: true, clearError: true);

    try {
      final repo = ref.read(volunteersRepositoryProvider);
      final result = await repo.listVolunteers(
        search: state.searchQuery.isNotEmpty ? state.searchQuery : null,
        city: state.selectedCity,
        available: state.selectedAvailability,
        page: 1,
        limit: 20,
      );

      state = state.copyWith(
        isLoading: false,
        volunteers: result.data,
        totalRecords: result.pagination.totalRecords,
        page: 1,
        hasNext: result.pagination.hasNext,
      );
    } on AppException catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.message);
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Failed to load volunteers directory.',
      );
    }
  }

  /// Loads the next page of volunteers.
  Future<void> loadMore() async {
    if (state.isLoading || state.isFetchingMore || !state.hasNext) return;

    state = state.copyWith(isFetchingMore: true);

    try {
      final repo = ref.read(volunteersRepositoryProvider);
      final nextPage = state.page + 1;
      final result = await repo.listVolunteers(
        search: state.searchQuery.isNotEmpty ? state.searchQuery : null,
        city: state.selectedCity,
        available: state.selectedAvailability,
        page: nextPage,
        limit: 20,
      );

      state = state.copyWith(
        isFetchingMore: false,
        volunteers: [...state.volunteers, ...result.data],
        totalRecords: result.pagination.totalRecords,
        page: nextPage,
        hasNext: result.pagination.hasNext,
      );
    } catch (_) {
      state = state.copyWith(isFetchingMore: false);
    }
  }

  /// Debounced search update.
  void setSearch(String query) {
    if (query == state.searchQuery) return;
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 350), () {
      state = state.copyWith(searchQuery: query);
      loadInitial();
    });
  }

  /// Filter by city.
  void setCity(String? city) {
    if (city == state.selectedCity) return;
    if (city == null || city.trim().isEmpty || city == 'All Cities') {
      state = state.copyWith(clearCity: true);
    } else {
      state = state.copyWith(selectedCity: city.trim());
    }
    loadInitial();
  }

  /// Filter by availability status.
  void setAvailability(bool? available) {
    if (available == state.selectedAvailability) return;
    if (available == null) {
      state = state.copyWith(clearAvailability: true);
    } else {
      state = state.copyWith(selectedAvailability: available);
    }
    loadInitial();
  }

  /// Refresh directory list.
  Future<void> refresh() async {
    await loadInitial();
  }
}
