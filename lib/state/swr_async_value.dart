import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thukit/core.dart' show ThuKitException;
import 'package:thukit/read.dart' as provenance;

import '../data/thukit_failure.dart';

/// Stale-While-Revalidate state transition helpers for Riverpod [AsyncValue].
///
/// Preserves existing cached/loaded data across refreshes so widgets never
/// replace already-rendered content with a full-screen loading skeleton.
extension SwrAsyncValueX<T> on AsyncValue<T> {
  /// Marks the state as refreshing while keeping [value] intact if present.
  AsyncValue<T> toSwrLoading() => hasValue
      // ignore: invalid_use_of_internal_member
      ? AsyncLoading<T>().copyWithPrevious(this)
      : AsyncLoading<T>();

  /// Records a refresh error while keeping [value] intact if present.
  AsyncValue<T> toSwrError(Object error, StackTrace stack) => hasValue
      // ignore: invalid_use_of_internal_member
      ? AsyncError<T>(error, stack).copyWithPrevious(this)
      : AsyncError<T>(error, stack);
}

/// Returns `true` when [error] represents a local cache miss from a `cacheOnly`
/// read so SWR loaders should fall through to a live / `preferFreshCache` fetch.
bool isSwrCacheMissError(Object error) {
  if (error is UnimplementedError || error is UnsupportedError) return true;
  if (error is ThuKitFailure) {
    return error.code == 'cache_miss' || error.code == 'not_found';
  }
  if (error is ThuKitException) {
    return error.code == 'cache_miss' || error.code == 'not_found';
  }
  return false;
}

/// Schedules a background SWR refresh after `AsyncNotifier.build` commits its
/// cached `AsyncData` state, cancelling automatically if the provider disposes.
void scheduleSwrBackgroundRefresh(
  Ref ref, {
  required bool Function() isCurrent,
  required Future<void> Function() run,
}) {
  late final Timer timer;
  timer = Timer(Duration.zero, () {
    if (!ref.mounted || !isCurrent()) return;
    unawaited(run());
  });
  ref.onDispose(timer.cancel);
}

/// Stale-While-Revalidate initial loader for Riverpod [AsyncNotifier.build].
///
/// 1. Attempts a 0ms local disk/memory cache read via [readCacheOnly].
/// 2. On cache hit: returns the cached payload immediately (preventing
///    full-screen or full-card skeletons when cached data already exists).
///    When the hit is explicitly [provenance.CacheFreshness.stale], schedules
///    an in-place background refresh via [scheduleBackgroundRefresh].
/// 3. On cache miss: falls through to [readPreferFresh] for the initial live load.
Future<provenance.ReadResult<T>> loadSwrReadResult<T>({
  required Future<provenance.ReadResult<T>> Function() readCacheOnly,
  required Future<provenance.ReadResult<T>> Function() readPreferFresh,
  required void Function() scheduleBackgroundRefresh,
}) async {
  try {
    final cached = await readCacheOnly();
    if (cached.metadata.source != provenance.ReadSource.live &&
        cached.metadata.freshness == provenance.CacheFreshness.stale) {
      scheduleBackgroundRefresh();
    }
    return cached;
  } on Object catch (error) {
    if (!isSwrCacheMissError(error)) {
      rethrow;
    }
  }
  return readPreferFresh();
}
