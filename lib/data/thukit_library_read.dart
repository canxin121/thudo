import 'package:thukit/core.dart' show ThuKitClient;
import 'package:thukit/library.dart' as sdk;
import 'package:thukit/read.dart' as provenance;

import 'thukit_failure.dart';

/// Narrow read surface over the SDK's library client.
///
/// Production wraps the single app-scope Client, and offline tests provide a
/// deterministic fake. Every selector after the root directory is one of the
/// SDK's opaque references; Flutter never passes a free library id, an array
/// index, or a raw area number.
abstract interface class ThuKitLibraryRead {
  /// Root library directory. A successful refresh invalidates every floor,
  /// section, opening-window, seat, and socket reference derived from the
  /// previous directory.
  Future<provenance.ReadResult<sdk.LibraryDirectory>> directory({
    provenance.ReadPolicy policy = provenance.ReadPolicy.preferFreshCache,
  });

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

  /// Personal seat reservations currently recorded for this account.
  Future<provenance.ReadResult<sdk.LibraryReservations>> reservations();
}

/// Adapts the app-scope client's library reader to [ThuKitLibraryRead].
/// It converts SDK errors into [ThuKitFailure] and never caches results
/// itself.
final class ClientLibraryRead implements ThuKitLibraryRead {
  const ClientLibraryRead(this._client);

  final ThuKitClient _client;

  @override
  Future<provenance.ReadResult<sdk.LibraryDirectory>> directory({
    provenance.ReadPolicy policy = provenance.ReadPolicy.preferFreshCache,
  }) => ThuKitFailure.guard(() => _client.library.directory(policy: policy));

  @override
  Future<provenance.ReadResult<sdk.LibraryFloors>> floors(
    sdk.LibraryReference library,
  ) => ThuKitFailure.guard(() => _client.library.floors(library));

  @override
  Future<provenance.ReadResult<sdk.LibrarySections>> sections({
    required sdk.LibraryFloorReference floor,
    required sdk.LibraryDay day,
  }) => ThuKitFailure.guard(
    () => _client.library.sections(floor: floor, day: day),
  );

  @override
  Future<provenance.ReadResult<sdk.LibraryTimeWindows>> timeWindows(
    sdk.LibrarySectionReference section,
  ) => ThuKitFailure.guard(() => _client.library.timeWindows(section));

  @override
  Future<provenance.ReadResult<sdk.LibraryAvailability>> seats(
    sdk.LibraryTimeWindowReference window,
  ) => ThuKitFailure.guard(() => _client.library.seats(window));

  @override
  Future<provenance.ReadResult<sdk.LibrarySockets>> sockets(
    sdk.LibraryAvailabilityReference availability,
  ) => ThuKitFailure.guard(() => _client.library.sockets(availability));

  @override
  Future<provenance.ReadResult<sdk.LibraryReservations>> reservations() =>
      ThuKitFailure.guard(() => _client.library.reservations());
}
