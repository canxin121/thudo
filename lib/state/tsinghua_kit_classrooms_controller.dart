import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tsinghua_kit/classrooms.dart' as sdk;
import 'package:tsinghua_kit/read.dart' as provenance;

import '../data/tsinghua_kit_classrooms_read.dart';
import '../data/tsinghua_kit_failure.dart';
import 'tsinghua_kit_client_provider.dart';

/// The app-scope classrooms reader. It resolves to the one Client created by
/// [tsinghuaKitClientProvider]; offline tests override this provider with a
/// deterministic fake. Until the production route switches, the legacy
/// classroom repository remains the only live path.
final tsinghuaKitClassroomsReadProvider =
    FutureProvider<TsinghuaKitClassroomsRead>((ref) async {
      final client = await ref.watch(tsinghuaKitClientProvider.future);
      return ClientClassroomsRead(client);
    });

/// Message mapping for classroom failures shown to the user. Only the SDK's
/// structured error or the generic fallback may be rendered.
String classroomsFailureMessage(Object error) => switch (error) {
  TsinghuaKitFailure failure => tsinghuaKitErrorMessage(failure),
  _ => '教室信息读取失败，请稍后重试',
};

/// The building directory is the prerequisite of every weekly matrix read;
/// its building references become invalid after a successful refresh.
final tsinghuaKitClassroomBuildingsProvider =
    AsyncNotifierProvider.autoDispose<
      TsinghuaKitClassroomBuildingsController,
      provenance.ReadResult<sdk.ClassroomBuildings>
    >(TsinghuaKitClassroomBuildingsController.new, retry: (_, _) => null);

class TsinghuaKitClassroomBuildingsController
    extends AsyncNotifier<provenance.ReadResult<sdk.ClassroomBuildings>> {
  Future<void>? _refresh;
  int _generation = 0;

  @override
  Future<provenance.ReadResult<sdk.ClassroomBuildings>> build() async {
    final generation = ++_generation;
    _refresh = null;
    ref.onDispose(() => _generation++);
    final read = await ref.watch(tsinghuaKitClassroomsReadProvider.future);
    final result = await read.buildings();
    if (!ref.mounted || generation != _generation) {
      throw StateError('教室楼栋会话已改变');
    }
    return result;
  }

  Future<void> refresh() {
    if (_refresh != null) return _refresh!;
    if (state.isLoading) return Future<void>.value();
    final generation = _generation;
    state = const AsyncLoading();
    return _refresh = () async {
      try {
        final read = await ref.read(tsinghuaKitClassroomsReadProvider.future);
        if (!ref.mounted || generation != _generation) return;
        final result = await read.buildings();
        if (ref.mounted && generation == _generation) {
          state = AsyncData(result);
        }
      } on Object catch (error, stack) {
        if (ref.mounted && generation == _generation) {
          state = AsyncError(error, stack);
        }
      } finally {
        if (generation == _generation) _refresh = null;
      }
    }();
  }

  /// Weekly room matrix for one building from the latest directory. Omit
  /// [week] to use the source-provided building default; Rust bounds explicit
  /// weeks before any request is sent.
  Future<provenance.ReadResult<sdk.ClassroomAvailability>> loadAvailability({
    required sdk.ClassroomBuildingReference building,
    int? week,
  }) async {
    final read = await ref.read(tsinghuaKitClassroomsReadProvider.future);
    return read.availability(building: building, week: week);
  }
}
