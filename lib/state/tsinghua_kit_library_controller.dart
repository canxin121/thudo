import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tsinghua_kit/library.dart' as sdk;
import 'package:tsinghua_kit/read.dart' as provenance;

import '../data/tsinghua_kit_failure.dart';
import '../data/tsinghua_kit_library_read.dart';
import 'tsinghua_kit_client_provider.dart';

/// The app-scope library reader. It resolves to the one Client created by
/// [tsinghuaKitClientProvider]; offline tests override this provider with a
/// deterministic fake. Until the production route switches, the legacy
/// library repository remains the only live path.
final tsinghuaKitLibraryReadProvider = FutureProvider<TsinghuaKitLibraryRead>((
  ref,
) async {
  final client = await ref.watch(tsinghuaKitClientProvider.future);
  return ClientLibraryRead(client);
});

/// Message mapping for library failures shown to the user. Only the SDK's
/// structured error or the generic fallback may be rendered.
String libraryFailureMessage(Object error) => switch (error) {
  TsinghuaKitFailure failure => tsinghuaKitErrorMessage(failure),
  _ => '图书馆读取失败，请稍后重试',
};

/// The root directory is the prerequisite of every downstream library read;
/// its references become invalid after a successful refresh.
final tsinghuaKitLibraryDirectoryProvider =
    AsyncNotifierProvider.autoDispose<
      TsinghuaKitLibraryDirectoryController,
      provenance.ReadResult<sdk.LibraryDirectory>
    >(TsinghuaKitLibraryDirectoryController.new, retry: (_, _) => null);

class TsinghuaKitLibraryDirectoryController
    extends AsyncNotifier<provenance.ReadResult<sdk.LibraryDirectory>> {
  Future<void>? _refresh;
  int _generation = 0;

  @override
  Future<provenance.ReadResult<sdk.LibraryDirectory>> build() async {
    final generation = ++_generation;
    _refresh = null;
    ref.onDispose(() => _generation++);
    final read = await ref.watch(tsinghuaKitLibraryReadProvider.future);
    final result = await read.directory();
    if (!ref.mounted || generation != _generation) {
      throw StateError('图书馆会话已改变');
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
        final read = await ref.read(tsinghuaKitLibraryReadProvider.future);
        if (!ref.mounted || generation != _generation) return;
        final result = await read.directory();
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

  /// Floors for a location from the latest directory.
  Future<provenance.ReadResult<sdk.LibraryFloors>> loadFloors(
    sdk.LibraryReference library,
  ) async {
    final read = await ref.read(tsinghuaKitLibraryReadProvider.future);
    return read.floors(library);
  }

  /// Sections for today or tomorrow from the latest floor result.
  Future<provenance.ReadResult<sdk.LibrarySections>> loadSections({
    required sdk.LibraryFloorReference floor,
    required sdk.LibraryDay day,
  }) async {
    final read = await ref.read(tsinghuaKitLibraryReadProvider.future);
    return read.sections(floor: floor, day: day);
  }

  /// Opening windows for a section from the latest section result.
  Future<provenance.ReadResult<sdk.LibraryTimeWindows>> loadTimeWindows(
    sdk.LibrarySectionReference section,
  ) async {
    final read = await ref.read(tsinghuaKitLibraryReadProvider.future);
    return read.timeWindows(section);
  }

  /// Live seat availability for a current opening-window reference.
  Future<provenance.ReadResult<sdk.LibraryAvailability>> loadSeats(
    sdk.LibraryTimeWindowReference window,
  ) async {
    final read = await ref.read(tsinghuaKitLibraryReadProvider.future);
    return read.seats(window);
  }

  /// Independent socket states for a prior seat-availability result.
  Future<provenance.ReadResult<sdk.LibrarySockets>> loadSockets(
    sdk.LibraryAvailabilityReference availability,
  ) async {
    final read = await ref.read(tsinghuaKitLibraryReadProvider.future);
    return read.sockets(availability);
  }
}
