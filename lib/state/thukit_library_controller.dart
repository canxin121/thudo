import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'swr_async_value.dart';
import 'package:flutter/foundation.dart';
import 'package:thukit/library.dart' as sdk;
import 'package:thukit/library_room.dart' as library_room;
import 'package:thukit/read.dart' as provenance;

import '../core/service_data_sync.dart';
import '../data/thukit_failure.dart';
import '../data/thukit_library_read.dart';
import 'thukit_campus_life_extra_controller.dart' show libraryRoomRecordsProvider;
import 'thukit_client_provider.dart';

/// The app-scope library reader. It resolves to the one Client created by
/// [thuKitClientProvider]; offline tests override this provider with a
/// deterministic fake. Until the production route switches, the legacy
/// library repository remains the only live path.
final thuKitLibraryReadProvider = FutureProvider<ThuKitLibraryRead>((
  ref,
) async {
  final client = await ref.watch(thuKitClientProvider.future);
  return ClientLibraryRead(client);
});

/// Message mapping for library failures shown to the user. Only the SDK's
/// structured error or the generic fallback may be rendered.
String libraryFailureMessage(Object error) => switch (error) {
  ThuKitFailure failure => thuKitErrorMessage(failure),
  _ => '图书馆读取失败，请稍后重试',
};

/// The root directory is the prerequisite of every downstream library read;
/// its references become invalid after a successful refresh.
final thuKitLibraryDirectoryProvider =
    AsyncNotifierProvider.autoDispose<
      ThuKitLibraryDirectoryController,
      provenance.ReadResult<sdk.LibraryDirectory>
    >(ThuKitLibraryDirectoryController.new, retry: (_, _) => null);

class ThuKitLibraryDirectoryController
    extends AsyncNotifier<provenance.ReadResult<sdk.LibraryDirectory>> {
  static const _syncServiceId = 'library';

  Future<void>? _refresh;
  int _generation = 0;
  int _lastSyncRevision = 0;
  bool _notifyingSync = false;

  @override
  Future<provenance.ReadResult<sdk.LibraryDirectory>> build() async {
    final generation = ++_generation;
    _refresh = null;
    _lastSyncRevision = ServiceDataSyncBus.instance.revisionOf(_syncServiceId);
    var lastResetGen = ServiceDataSyncBus.instance.resetGeneration;
    void handleSync() {
      if (!ref.mounted || generation != _generation || _notifyingSync) return;
      final nextRevision = ServiceDataSyncBus.instance.revisionOf(
        _syncServiceId,
      );
      final nextResetGen = ServiceDataSyncBus.instance.resetGeneration;
      if (nextRevision == _lastSyncRevision && nextResetGen == lastResetGen) {
        return;
      }
      _lastSyncRevision = nextRevision;
      lastResetGen = nextResetGen;
      ref.invalidateSelf();
    }

    ServiceDataSyncBus.instance.addListener(handleSync);
    ref.onDispose(() {
      _generation++;
      ServiceDataSyncBus.instance.removeListener(handleSync);
    });
    final read = await ref.watch(thuKitLibraryReadProvider.future);
    final result = await loadSwrReadResult(
      readCacheOnly: () => read.directory(
        policy: provenance.ReadPolicy.cacheOnly,
      ),
      readPreferFresh: () => read.directory(
        policy: provenance.ReadPolicy.preferFreshCache,
      ),
      scheduleBackgroundRefresh: () => scheduleSwrBackgroundRefresh(
        ref,
        isCurrent: () => generation == _generation,
        run: refresh,
      ),
    );
    if (!ref.mounted || generation != _generation) {
      throw StateError('图书馆会话已改变');
    }
    return result;
  }

  void _notifySyncUpdated() {
    _notifyingSync = true;
    try {
      ServiceDataSyncBus.instance.notifyUpdated(_syncServiceId);
    } finally {
      _lastSyncRevision = ServiceDataSyncBus.instance.revisionOf(
        _syncServiceId,
      );
      _notifyingSync = false;
    }
  }

  Future<void> refresh() {
    if (_refresh != null) return _refresh!;
    if (state.isLoading) return Future<void>.value();
    final generation = _generation;
    state = state.toSwrLoading();
    return _refresh = () async {
      try {
        final read = await ref.read(thuKitLibraryReadProvider.future);
        if (!ref.mounted || generation != _generation) return;
        final result = await read.directory(
          policy: provenance.ReadPolicy.refresh,
        );
        if (ref.mounted && generation == _generation) {
          state = AsyncData(result);
          _notifySyncUpdated();
        }
      } on Object catch (error, stack) {
        if (ref.mounted && generation == _generation) {
          state = state.toSwrError(error, stack);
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
    final read = await ref.read(thuKitLibraryReadProvider.future);
    return read.floors(library);
  }

  /// Sections for today or tomorrow from the latest floor result.
  Future<provenance.ReadResult<sdk.LibrarySections>> loadSections({
    required sdk.LibraryFloorReference floor,
    required sdk.LibraryDay day,
  }) async {
    final read = await ref.read(thuKitLibraryReadProvider.future);
    return read.sections(floor: floor, day: day);
  }

  /// Opening windows for a section from the latest section result.
  Future<provenance.ReadResult<sdk.LibraryTimeWindows>> loadTimeWindows(
    sdk.LibrarySectionReference section,
  ) async {
    final read = await ref.read(thuKitLibraryReadProvider.future);
    return read.timeWindows(section);
  }

  /// Live seat availability for a current opening-window reference.
  Future<provenance.ReadResult<sdk.LibraryAvailability>> loadSeats(
    sdk.LibraryTimeWindowReference window,
  ) async {
    final read = await ref.read(thuKitLibraryReadProvider.future);
    return read.seats(window);
  }

  /// Independent socket states for a prior seat-availability result.
  Future<provenance.ReadResult<sdk.LibrarySockets>> loadSockets(
    sdk.LibraryAvailabilityReference availability,
  ) async {
    final read = await ref.read(thuKitLibraryReadProvider.future);
    return read.sockets(availability);
  }
}


/// Personal seat reservations currently recorded for the account, kept in sync
/// with the `'library'` [ServiceDataSyncBus] channel.
final thuKitLibraryReservationsProvider =
    AsyncNotifierProvider.autoDispose<
      ThuKitLibraryReservationsController,
      provenance.ReadResult<sdk.LibraryReservations>
    >(ThuKitLibraryReservationsController.new, retry: (_, _) => null);

class ThuKitLibraryReservationsController
    extends AsyncNotifier<provenance.ReadResult<sdk.LibraryReservations>> {
  static const _syncServiceId = 'library';

  Future<void>? _refresh;
  int _generation = 0;
  int _lastSyncRevision = 0;
  bool _notifyingSync = false;

  @override
  Future<provenance.ReadResult<sdk.LibraryReservations>> build() async {
    final generation = ++_generation;
    _refresh = null;
    _lastSyncRevision = ServiceDataSyncBus.instance.revisionOf(_syncServiceId);
    var lastResetGen = ServiceDataSyncBus.instance.resetGeneration;
    void handleSync() {
      if (!ref.mounted || generation != _generation || _notifyingSync) return;
      final nextRevision = ServiceDataSyncBus.instance.revisionOf(
        _syncServiceId,
      );
      final nextResetGen = ServiceDataSyncBus.instance.resetGeneration;
      if (nextRevision == _lastSyncRevision && nextResetGen == lastResetGen) {
        return;
      }
      _lastSyncRevision = nextRevision;
      lastResetGen = nextResetGen;
      ref.invalidateSelf();
    }

    ServiceDataSyncBus.instance.addListener(handleSync);
    ref.onDispose(() {
      _generation++;
      ServiceDataSyncBus.instance.removeListener(handleSync);
    });
    final read = await ref.watch(thuKitLibraryReadProvider.future);
    final result = await read.reservations();
    if (!ref.mounted || generation != _generation) {
      throw StateError('图书馆会话已改变');
    }
    return result;
  }

  void _notifySyncUpdated() {
    _notifyingSync = true;
    try {
      ServiceDataSyncBus.instance.notifyUpdated(_syncServiceId);
    } finally {
      _lastSyncRevision = ServiceDataSyncBus.instance.revisionOf(
        _syncServiceId,
      );
      _notifyingSync = false;
    }
  }

  Future<void> refresh() {
    if (_refresh != null) return _refresh!;
    if (state.isLoading) return Future<void>.value();
    final generation = _generation;
    final previous = state;
    state = previous.toSwrLoading();
    late final Future<void> run;
    run = () async {
      try {
        final read = await ref.read(thuKitLibraryReadProvider.future);
        final result = await read.reservations();
        if (!ref.mounted || generation != _generation) return;
        state = AsyncData(result);
        _notifySyncUpdated();
      } catch (error, stackTrace) {
        if (!ref.mounted || generation != _generation) return;
        if (previous.hasValue) {
          state = previous;
        } else {
          state = AsyncError(error, stackTrace);
        }
      } finally {
        if (identical(_refresh, run)) {
          _refresh = null;
        }
      }
    }();
    _refresh = run;
    return run;
  }
}

/// Combined snapshot backing the Library glance card:
/// - Priority 1: active personal seat & study room reservations
/// - Priority 2: occupancy progress across commonly used libraries
@immutable
class LibraryGlanceSnapshot {
  const LibraryGlanceSnapshot({
    this.directory,
    this.seatReservations,
    this.roomRecords = const <library_room.LibraryRoomRecord>[],
  });

  final provenance.ReadResult<sdk.LibraryDirectory>? directory;
  final provenance.ReadResult<sdk.LibraryReservations>? seatReservations;
  final List<library_room.LibraryRoomRecord> roomRecords;

  /// Picks the freshest available [provenance.ReadMetadata] across the seat
  /// reservation and directory reads so relative cache age stays accurate.
  provenance.ReadMetadata? get latestMetadata {
    final seatMeta = seatReservations?.metadata;
    final dirMeta = directory?.metadata;
    if (seatMeta == null) return dirMeta;
    if (dirMeta == null) return seatMeta;
    return seatMeta.observedAt.isAfter(dirMeta.observedAt) ? seatMeta : dirMeta;
  }
}

/// Shared glance provider for the Library card. Combines the shared directory,
/// seat reservation, and study room reservation providers with graceful
/// per-source degradation so a single unavailable sub-source never blocks the
/// card.
final thuKitLibraryGlanceProvider =
    FutureProvider.autoDispose<LibraryGlanceSnapshot>((ref) async {
      final directoryFuture = ref
          .watch(thuKitLibraryDirectoryProvider.future)
          .then<provenance.ReadResult<sdk.LibraryDirectory>?>((v) => v)
          .catchError((Object _, StackTrace _) => null);
      final seatFuture = ref
          .watch(thuKitLibraryReservationsProvider.future)
          .then<provenance.ReadResult<sdk.LibraryReservations>?>((v) => v)
          .catchError((Object _, StackTrace _) => null);
      final roomFuture = ref
          .watch(libraryRoomRecordsProvider.future)
          .catchError(
            (Object _, StackTrace _) =>
                const <library_room.LibraryRoomRecord>[],
          );

      final directory = await directoryFuture;
      final seatReservations = await seatFuture;
      final roomRecords = await roomFuture;

      if (directory == null &&
          seatReservations == null &&
          roomRecords.isEmpty) {
        final fallbackDir = await ref.watch(
          thuKitLibraryDirectoryProvider.future,
        );
        return LibraryGlanceSnapshot(
          directory: fallbackDir,
          seatReservations: null,
          roomRecords: const <library_room.LibraryRoomRecord>[],
        );
      }
      return LibraryGlanceSnapshot(
        directory: directory,
        seatReservations: seatReservations,
        roomRecords: roomRecords,
      );
    });
