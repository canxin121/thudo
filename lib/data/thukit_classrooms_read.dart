import 'package:thukit/classrooms.dart' as sdk;
import 'package:thukit/core.dart' show ThuKitClient;
import 'package:thukit/read.dart' as provenance;

import 'thukit_failure.dart';

/// Narrow read surface over the SDK's classrooms client.
///
/// Production wraps the single app-scope Client, and offline tests provide a
/// deterministic fake. Weekly availability is requested with a building
/// reference from the current directory, never with a display index or a
/// free building id.
abstract interface class ThuKitClassroomsRead {
  /// Current building directory. A successful refresh invalidates references
  /// returned by the previous directory.
  Future<provenance.ReadResult<sdk.ClassroomBuildings>> buildings({
    provenance.ReadPolicy policy = provenance.ReadPolicy.preferFreshCache,
  });

  /// Weekly room matrix for one building from the latest directory. Omit
  /// [week] to use the source-provided building default; explicit weeks are
  /// validated and bounded by Rust.
  Future<provenance.ReadResult<sdk.ClassroomAvailability>> availability({
    required sdk.ClassroomBuildingReference building,
    int? week,
  });
}

/// Adapts the app-scope client's classrooms reader to
/// [ThuKitClassroomsRead]. It converts SDK errors into
/// [ThuKitFailure] and never caches results itself.
final class ClientClassroomsRead implements ThuKitClassroomsRead {
  const ClientClassroomsRead(this._client);

  final ThuKitClient _client;

  @override
  Future<provenance.ReadResult<sdk.ClassroomBuildings>> buildings({
    provenance.ReadPolicy policy = provenance.ReadPolicy.preferFreshCache,
  }) => ThuKitFailure.guard(() => _client.classrooms.buildings(policy: policy));

  @override
  Future<provenance.ReadResult<sdk.ClassroomAvailability>> availability({
    required sdk.ClassroomBuildingReference building,
    int? week,
  }) => ThuKitFailure.guard(
    () => _client.classrooms.availability(building: building, week: week),
  );
}
