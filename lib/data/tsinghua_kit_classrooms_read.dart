import 'package:tsinghua_kit/classrooms.dart' as sdk;
import 'package:tsinghua_kit/core.dart' show TsinghuaKitClient;
import 'package:tsinghua_kit/read.dart' as provenance;

import 'tsinghua_kit_failure.dart';

/// Narrow read surface over the SDK's classrooms client.
///
/// Production wraps the single app-scope Client, and offline tests provide a
/// deterministic fake. Weekly availability is requested with a building
/// reference from the current directory, never with a display index or a
/// free building id.
abstract interface class TsinghuaKitClassroomsRead {
  /// Current building directory. A successful refresh invalidates references
  /// returned by the previous directory.
  Future<provenance.ReadResult<sdk.ClassroomBuildings>> buildings();

  /// Weekly room matrix for one building from the latest directory. Omit
  /// [week] to use the source-provided building default; explicit weeks are
  /// validated and bounded by Rust.
  Future<provenance.ReadResult<sdk.ClassroomAvailability>> availability({
    required sdk.ClassroomBuildingReference building,
    int? week,
  });
}

/// Adapts the app-scope client's classrooms reader to
/// [TsinghuaKitClassroomsRead]. It converts SDK errors into
/// [TsinghuaKitFailure] and never caches results itself.
final class ClientClassroomsRead implements TsinghuaKitClassroomsRead {
  const ClientClassroomsRead(this._client);

  final TsinghuaKitClient _client;

  @override
  Future<provenance.ReadResult<sdk.ClassroomBuildings>> buildings() =>
      TsinghuaKitFailure.guard(() => _client.classrooms.buildings());

  @override
  Future<provenance.ReadResult<sdk.ClassroomAvailability>> availability({
    required sdk.ClassroomBuildingReference building,
    int? week,
  }) => TsinghuaKitFailure.guard(
    () => _client.classrooms.availability(building: building, week: week),
  );
}
