import 'package:flutter_riverpod/flutter_riverpod.dart';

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
