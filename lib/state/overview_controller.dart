import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thyou/data/overview_repository.dart';
import 'package:thyou/data/campus_runtime.dart';
import 'package:thyou/features/overview/overview_data.dart';

import 'campus_auth_controller.dart';

final overviewRepositoryProvider = Provider<OverviewRepository>((ref) {
  final runtime = ref.watch(campusRuntimeProvider.future);
  return OverviewRepository(
    loader: ({required date}) async {
      final gateway = await runtime;
      try {
        return await gateway.loadOverview(date: date);
      } finally {
        if (ref.mounted && gateway is! CampusRuntimeStatusSource) {
          unawaited(
            ref.read(campusAuthProvider.notifier).synchronizeFromRuntime(),
          );
        }
      }
    },
  );
});

final overviewProvider =
    AsyncNotifierProvider.autoDispose<OverviewController, OverviewData>(
      OverviewController.new,
    );

class OverviewController extends AsyncNotifier<OverviewData> {
  @override
  FutureOr<OverviewData> build() {
    return ref.watch(overviewRepositoryProvider).load();
  }

  Future<void> refresh() async {
    // Keep the last source-backed result visible while Rust decides whether
    // the read is a fresh-cache hit, a bounded live refresh, or a stale-cache
    // fallback. Replacing it with a bare loading state would make a brief
    // foreground transition look like an empty/error page and would discard
    // the exact result that the cache layer is meant to preserve.
    state = await AsyncValue.guard(
      () => ref.read(overviewRepositoryProvider).load(),
    );
  }
}
