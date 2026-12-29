import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'swr_async_value.dart';
import 'package:thukit/learn.dart' as sdk;
import 'package:thukit/read.dart' as provenance;

import '../core/service_data_sync.dart';
import '../data/thukit_failure.dart';
import '../data/thukit_learn_read.dart';
import 'thukit_client_provider.dart';

/// The app-scope Learn reader. It resolves to the one Client created by
/// [thuKitClientProvider]; offline tests override this provider with a
/// deterministic fake. Until the production route switches, the legacy learn
/// repositories remain the only live path.
final thuKitLearnReadProvider = FutureProvider<ThuKitLearnRead>((
  ref,
) async {
  final client = await ref.watch(thuKitClientProvider.future);
  return ClientLearnRead(client);
});

/// Message mapping for Learn failures shown to the user. Only the SDK's
/// structured error or the generic fallback may be rendered.
String learnFailureMessage(Object error) => switch (error) {
  ThuKitFailure failure => thuKitErrorMessage(failure),
  _ => '网络学堂读取失败，请稍后重试',
};

/// The course directory is the prerequisite of every course-scoped Learn
/// read. A successful refresh replaces the course references, so pages must
/// re-select a course from the latest value instead of keeping an old one.
final thuKitLearnCoursesProvider =
    AsyncNotifierProvider.autoDispose<
      ThuKitLearnCoursesController,
      provenance.ReadResult<sdk.LearnCourseCatalog>
    >(ThuKitLearnCoursesController.new, retry: (_, _) => null);

class ThuKitLearnCoursesController
    extends AsyncNotifier<provenance.ReadResult<sdk.LearnCourseCatalog>> {
  static const _syncServiceId = 'learn';

  Future<void>? _refresh;
  int _generation = 0;
  int _lastSyncRevision = 0;
  bool _notifyingSync = false;

  @override
  Future<provenance.ReadResult<sdk.LearnCourseCatalog>> build() async {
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
    final read = await ref.watch(thuKitLearnReadProvider.future);
    final result = await loadSwrReadResult(
      readCacheOnly: () => read.courses(
        policy: provenance.ReadPolicy.cacheOnly,
      ),
      readPreferFresh: () => read.courses(
        policy: provenance.ReadPolicy.preferFreshCache,
      ),
      scheduleBackgroundRefresh: () => scheduleSwrBackgroundRefresh(
        ref,
        isCurrent: () => generation == _generation,
        run: refresh,
      ),
    );
    if (!ref.mounted || generation != _generation) {
      throw StateError('网络学堂课程会话已改变');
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
        final read = await ref.read(thuKitLearnReadProvider.future);
        if (!ref.mounted || generation != _generation) return;
        final result = await read.courses(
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
}

/// Write and export actions backed by `package:thukit/learn.dart`
/// ([sdk.LearnClient]).
///
/// Offline tests override [thuKitLearnActionsProvider] with a deterministic
/// fake without constructing a Rust runtime.
abstract interface class ThuKitLearnActions {
  Future<sdk.LearnAnnouncementReadReceipt> markAnnouncementRead({
    required String courseId,
    required String announcementId,
  });

  Future<bool> setAnnouncementFavorite({
    required String announcementId,
    required bool favorited,
  });



  Future<String> buildIcsCalendar({
    required String calendarName,
    required List<sdk.LearnIcsEventInput> events,
  });
}

/// Adapts the app-scope client's [sdk.LearnClient] write and export endpoints
/// to [ThuKitLearnActions].
final class ClientLearnActions implements ThuKitLearnActions {
  const ClientLearnActions(this._learn);

  final sdk.LearnClient _learn;

  @override
  Future<sdk.LearnAnnouncementReadReceipt> markAnnouncementRead({
    required String courseId,
    required String announcementId,
  }) => ThuKitFailure.guard(
    () => _learn.markAnnouncementRead(
      courseId: courseId,
      announcementId: announcementId,
    ),
  );

  @override
  Future<bool> setAnnouncementFavorite({
    required String announcementId,
    required bool favorited,
  }) => ThuKitFailure.guard(
    () => _learn.setAnnouncementFavorite(
      announcementId: announcementId,
      favorited: favorited,
    ),
  );



  @override
  Future<String> buildIcsCalendar({
    required String calendarName,
    required List<sdk.LearnIcsEventInput> events,
  }) => ThuKitFailure.guard(
    () => _learn.buildIcsCalendar(
      calendarName: calendarName,
      events: events,
    ),
  );
}

/// App-scope Learn action surface backed by [thuKitClientProvider].
final thuKitLearnActionsProvider = FutureProvider<ThuKitLearnActions>((
  ref,
) async {
  final client = await ref.watch(thuKitClientProvider.future);
  return ClientLearnActions(client.learn);
});
