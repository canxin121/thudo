import 'package:tsinghua_kit/core.dart' show TsinghuaKitClient;
import 'package:tsinghua_kit/library.dart' as sdk;
import 'package:tsinghua_kit/read.dart' as provenance;

import 'tsinghua_kit_failure.dart';

/// Narrow read surface over the SDK's library client.
///
/// Production wraps the single app-scope Client, and offline tests provide a
/// deterministic fake. Every selector after the root directory is one of the
/// SDK's opaque references; Flutter never passes a free library id, an array
/// index, or a raw area number.
abstract interface class TsinghuaKitLibraryRead {
  /// Root library directory. A successful refresh invalidates every floor,
  /// section, opening-window, seat, and socket reference derived from the
  /// previous directory.
  Future<provenance.ReadResult<sdk.LibraryDirectory>> directory();

  Future<provenance.ReadResult<sdk.LibraryFloors>> floors(
    sdk.LibraryReference library,
  );

  Future<provenance.ReadResult<sdk.LibrarySections>> sections({
    required sdk.LibraryFloorReference floor,
    required sdk.LibraryDay day,
  });

  Future<provenance.ReadResult<sdk.LibraryTimeWindows>> timeWindows(
    sdk.LibrarySectionReference section,
  );

  Future<provenance.ReadResult<sdk.LibraryAvailability>> seats(
    sdk.LibraryTimeWindowReference window,
  );

  Future<provenance.ReadResult<sdk.LibrarySockets>> sockets(
    sdk.LibraryAvailabilityReference availability,
  );
}

/// Adapts the app-scope client's library reader to [TsinghuaKitLibraryRead].
/// It converts SDK errors into [TsinghuaKitFailure] and never caches results
/// itself.
final class ClientLibraryRead implements TsinghuaKitLibraryRead {
  const ClientLibraryRead(this._client);

  final TsinghuaKitClient _client;

  @override
  Future<provenance.ReadResult<sdk.LibraryDirectory>> directory() =>
      TsinghuaKitFailure.guard(() => _client.library.directory());

  @override
  Future<provenance.ReadResult<sdk.LibraryFloors>> floors(
    sdk.LibraryReference library,
  ) => TsinghuaKitFailure.guard(() => _client.library.floors(library));

  @override
  Future<provenance.ReadResult<sdk.LibrarySections>> sections({
    required sdk.LibraryFloorReference floor,
    required sdk.LibraryDay day,
  }) => TsinghuaKitFailure.guard(
    () => _client.library.sections(floor: floor, day: day),
  );

  @override
  Future<provenance.ReadResult<sdk.LibraryTimeWindows>> timeWindows(
    sdk.LibrarySectionReference section,
  ) => TsinghuaKitFailure.guard(() => _client.library.timeWindows(section));

  @override
  Future<provenance.ReadResult<sdk.LibraryAvailability>> seats(
    sdk.LibraryTimeWindowReference window,
  ) => TsinghuaKitFailure.guard(() => _client.library.seats(window));

  @override
  Future<provenance.ReadResult<sdk.LibrarySockets>> sockets(
    sdk.LibraryAvailabilityReference availability,
  ) => TsinghuaKitFailure.guard(() => _client.library.sockets(availability));
}
