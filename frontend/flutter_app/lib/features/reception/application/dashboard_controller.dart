import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:raahai/features/reception/data/dashboard_repository.dart';
import 'package:raahai/features/reception/data/models/dashboard_models.dart';

/// Async controller managing the aggregated Reception/Admin dashboard summary.
final dashboardControllerProvider =
    AutoDisposeAsyncNotifierProvider<DashboardController, DashboardSummary>(
  DashboardController.new,
);

class DashboardController extends AutoDisposeAsyncNotifier<DashboardSummary> {
  @override
  Future<DashboardSummary> build() {
    return ref.watch(dashboardRepositoryProvider).getSummary();
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => ref.read(dashboardRepositoryProvider).getSummary(),
    );
  }
}
