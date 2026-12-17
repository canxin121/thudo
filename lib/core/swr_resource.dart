import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../data/thukit_failure.dart';
import 'design_system/thudo_motion.dart';
import 'widgets/thudo_activity_indicator.dart';
import 'widgets/thudo_forui_primitives.dart';

/// Origin of data held by an [SwrPayload] or [SwrState].
enum SwrDataSource {
  live,
  memoryCache,
  persistentCache,
}

/// Freshness and provenance metadata for an SWR payload.
@immutable
class SwrMetadata {
  const SwrMetadata({
    required this.source,
    this.observedAt,
    this.isStale = false,
  });

  final SwrDataSource source;
  final DateTime? observedAt;
  final bool isStale;

  bool get isFromCache => source != SwrDataSource.live;

  SwrMetadata copyWith({
    SwrDataSource? source,
    DateTime? observedAt,
    bool clearObservedAt = false,
    bool? isStale,
  }) {
    return SwrMetadata(
      source: source ?? this.source,
      observedAt: clearObservedAt ? null : (observedAt ?? this.observedAt),
      isStale: isStale ?? this.isStale,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is SwrMetadata &&
        other.source == source &&
        other.observedAt == observedAt &&
        other.isStale == isStale;
  }

  @override
  int get hashCode => Object.hash(source, observedAt, isStale);

  @override
  String toString() =>
      'SwrMetadata(source: $source, observedAt: $observedAt, isStale: $isStale)';
}

/// A value paired with its [SwrMetadata].
@immutable
class SwrPayload<T> {
  const SwrPayload({
    required this.data,
    required this.metadata,
  });

  factory SwrPayload.live(T data, {DateTime? observedAt}) {
    return SwrPayload<T>(
      data: data,
      metadata: SwrMetadata(
        source: SwrDataSource.live,
        observedAt: observedAt ?? DateTime.now(),
        isStale: false,
      ),
    );
  }

  factory SwrPayload.memoryCache(
    T data, {
    DateTime? observedAt,
    bool isStale = true,
  }) {
    return SwrPayload<T>(
      data: data,
      metadata: SwrMetadata(
        source: SwrDataSource.memoryCache,
        observedAt: observedAt,
        isStale: isStale,
      ),
    );
  }

  factory SwrPayload.persistentCache(
    T data, {
    DateTime? observedAt,
    bool isStale = true,
  }) {
    return SwrPayload<T>(
      data: data,
      metadata: SwrMetadata(
        source: SwrDataSource.persistentCache,
        observedAt: observedAt,
        isStale: isStale,
      ),
    );
  }

  final T data;
  final SwrMetadata metadata;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is SwrPayload<T> &&
        other.data == data &&
        other.metadata == metadata;
  }

  @override
  int get hashCode => Object.hash(data, metadata);

  @override
  String toString() => 'SwrPayload(data: $data, metadata: $metadata)';
}

/// Immutable state snapshot for a Stale-While-Revalidate resource.
@immutable
class SwrState<T> {
  const SwrState({
    this.data,
    this.metadata,
    this.isInitialLoading = false,
    this.isRefreshing = false,
    this.error,
    this.errorObject,
    this.refreshError,
    this.refreshErrorObject,
  });

  const SwrState.initial()
      : data = null,
        metadata = null,
        isInitialLoading = false,
        isRefreshing = false,
        error = null,
        errorObject = null,
        refreshError = null,
        refreshErrorObject = null;

  final T? data;
  final SwrMetadata? metadata;

  /// True only when [data] is null and a load is in flight.
  final bool isInitialLoading;

  /// True when [data] is already visible and a live refresh is in flight.
  final bool isRefreshing;

  /// Blocking error when [data] is null.
  final String? error;

  /// Raw blocking error object paired with [error].
  final Object? errorObject;

  /// Non-blocking error when [data] is non-null and background refresh failed.
  final String? refreshError;

  /// Raw non-blocking refresh error object paired with [refreshError].
  final Object? refreshErrorObject;

  bool get hasData => data != null;

  bool get isFromCache => metadata?.isFromCache ?? false;

  /// Human-readable relative freshness label (e.g. "刚刚更新", "5 分钟前（缓存）").
  String get freshnessLabel => formatFreshnessLabel();

  /// Formats the freshness label relative to [now] (defaults to [DateTime.now]).
  String formatFreshnessLabel({DateTime? now}) {
    final meta = metadata;
    if (meta == null) return '';

    final cached = meta.isFromCache;
    final suffix = cached ? '（缓存）' : '';
    final observedAt = meta.observedAt;
    if (observedAt == null) {
      return cached ? '缓存数据' : '已更新';
    }

    final diff = (now ?? DateTime.now()).difference(observedAt);
    if (diff.inSeconds < 60) {
      return '刚刚更新$suffix';
    }
    if (diff.inMinutes < 60) {
      return '${diff.inMinutes} 分钟前$suffix';
    }
    if (diff.inHours < 24) {
      return '${diff.inHours} 小时前$suffix';
    }
    return '${diff.inDays} 天前$suffix';
  }

  SwrState<T> copyWith({
    T? data,
    bool clearData = false,
    SwrMetadata? metadata,
    bool clearMetadata = false,
    bool? isInitialLoading,
    bool? isRefreshing,
    String? error,
    Object? errorObject,
    bool clearError = false,
    String? refreshError,
    Object? refreshErrorObject,
    bool clearRefreshError = false,
  }) {
    return SwrState<T>(
      data: clearData ? null : (data ?? this.data),
      metadata: clearMetadata ? null : (metadata ?? this.metadata),
      isInitialLoading: isInitialLoading ?? this.isInitialLoading,
      isRefreshing: isRefreshing ?? this.isRefreshing,
      error: clearError ? null : (error ?? this.error),
      errorObject: clearError ? null : (errorObject ?? this.errorObject),
      refreshError:
          clearRefreshError ? null : (refreshError ?? this.refreshError),
      refreshErrorObject: clearRefreshError
          ? null
          : (refreshErrorObject ?? this.refreshErrorObject),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is SwrState<T> &&
        other.data == data &&
        other.metadata == metadata &&
        other.isInitialLoading == isInitialLoading &&
        other.isRefreshing == isRefreshing &&
        other.error == error &&
        other.errorObject == errorObject &&
        other.refreshError == refreshError &&
        other.refreshErrorObject == refreshErrorObject;
  }

  @override
  int get hashCode => Object.hash(
        data,
        metadata,
        isInitialLoading,
        isRefreshing,
        error,
        errorObject,
        refreshError,
        refreshErrorObject,
      );

  @override
  String toString() => 'SwrState('
      'hasData: $hasData, '
      'metadata: $metadata, '
      'isInitialLoading: $isInitialLoading, '
      'isRefreshing: $isRefreshing, '
      'error: $error, '
      'errorObject: $errorObject, '
      'refreshError: $refreshError, '
      'refreshErrorObject: $refreshErrorObject)';
}

/// Controller implementing the Stale-While-Revalidate (SWR) loading pattern:
/// 1. Show cached data immediately (0ms) when available.
/// 2. Refresh live data in the background and smoothly replace state on success.
/// 3. On refresh failure, keep cached data visible and expose [SwrState.refreshError].
class SwrController<T> extends ChangeNotifier {
  SwrController({
    required this.loadCache,
    required this.fetchLive,
    this.shouldRevalidate,
    this.formatError,
  });

  final Future<SwrPayload<T>?> Function() loadCache;
  final Future<SwrPayload<T>> Function() fetchLive;

  /// Optional freshness predicate evaluated when [loadCache] succeeds.
  /// Returning `false` keeps the fresh cached payload visible without issuing
  /// a background network fetch; [refresh] always bypasses this predicate.
  final bool Function(SwrPayload<T> cached)? shouldRevalidate;
  final String Function(Object error)? formatError;

  SwrState<T> _state = SwrState<T>.initial();
  int _generation = 0;
  bool _disposed = false;

  SwrState<T> get state => _state;
  bool get isDisposed => _disposed;

  /// Loads cached data first for instant display, then revalidates from live source.
  Future<void> load() async {
    if (_disposed) return;
    final gen = ++_generation;

    if (_state.hasData) {
      _emit(
        _state.copyWith(
          isInitialLoading: false,
          isRefreshing: true,
          clearError: true,
          clearRefreshError: true,
        ),
      );
    } else {
      _emit(
        SwrState<T>(
          isInitialLoading: true,
          isRefreshing: false,
        ),
      );
    }

    // Phase 1: Instant cache hydration.
    SwrPayload<T>? cached;
    try {
      cached = await loadCache();
    } catch (_) {
      cached = null;
    }

    if (_isStaleOrDisposed(gen)) return;

    if (cached != null) {
      final needsLiveRefresh =
          shouldRevalidate == null || shouldRevalidate!(cached);
      _emit(
        SwrState<T>(
          data: cached.data,
          metadata: cached.metadata,
          isInitialLoading: false,
          isRefreshing: needsLiveRefresh,
          error: null,
          refreshError: null,
        ),
      );
      if (!needsLiveRefresh) {
        return;
      }
    }

    // Phase 2: Background live revalidation.
    await _runLiveFetch(gen);
  }

  /// Immediately fetches live data while preserving any existing visible data.
  Future<void> refresh() async {
    if (_disposed) return;
    final gen = ++_generation;

    if (_state.hasData) {
      _emit(
        _state.copyWith(
          isInitialLoading: false,
          isRefreshing: true,
          clearError: true,
          clearRefreshError: true,
        ),
      );
    } else {
      _emit(
        SwrState<T>(
          isInitialLoading: true,
          isRefreshing: false,
        ),
      );
    }

    await _runLiveFetch(gen);
  }

  /// Dismisses a non-blocking [SwrState.refreshError] banner.
  void dismissRefreshError() {
    if (_disposed ||
        (_state.refreshError == null && _state.refreshErrorObject == null)) {
      return;
    }
    _emit(_state.copyWith(clearRefreshError: true));
  }

  Future<void> _runLiveFetch(int gen) async {
    try {
      final live = await fetchLive();
      if (_isStaleOrDisposed(gen)) return;

      _emit(
        SwrState<T>(
          data: live.data,
          metadata: live.metadata,
          isInitialLoading: false,
          isRefreshing: false,
          error: null,
          errorObject: null,
          refreshError: null,
          refreshErrorObject: null,
        ),
      );
    } catch (e) {
      if (_isStaleOrDisposed(gen)) return;
      final message = (formatError ?? thuKitErrorMessage)(e);

      if (_state.hasData) {
        _emit(
          _state.copyWith(
            isInitialLoading: false,
            isRefreshing: false,
            clearError: true,
            refreshError: message,
            refreshErrorObject: e,
          ),
        );
      } else {
        _emit(
          SwrState<T>(
            data: null,
            metadata: null,
            isInitialLoading: false,
            isRefreshing: false,
            error: message,
            errorObject: e,
            refreshError: null,
            refreshErrorObject: null,
          ),
        );
      }
    }
  }

  bool _isStaleOrDisposed(int gen) => _disposed || gen != _generation;

  void _emit(SwrState<T> next) {
    if (_disposed) return;
    _state = next;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    super.dispose();
  }
}

/// Non-blocking status bar for SWR resources.
///
/// Renders:
/// - A dismissible / retryable error strip when [SwrState.refreshError] is set.
/// - A subtle "正在刷新…" spinner when [SwrState.isRefreshing] is true.
/// - A subtle "上次更新于 …" badge when data is from cache.
/// - Nothing ([SizedBox.shrink]) when data is absent or freshly live.
class SwrStatusBanner<T> extends StatelessWidget {
  const SwrStatusBanner({
    super.key,
    required this.state,
    this.onRetry,
    this.onDismissError,
    this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    this.now,
  });

  final SwrState<T> state;
  final VoidCallback? onRetry;
  final VoidCallback? onDismissError;
  final EdgeInsetsGeometry padding;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final Widget? banner = _buildBanner(context);
    return ThudoAnimatedReveal(
      visible: banner != null,
      child: ThudoAnimatedSwitcher(
        duration: ThudoMotion.fast,
        child: banner ?? const SizedBox.shrink(key: ValueKey('swr-empty')),
      ),
    );
  }

  Widget? _buildBanner(BuildContext context) {
    if (!state.hasData) {
      return null;
    }

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final textStyle = theme.textTheme.bodySmall;

    if (state.refreshError != null) {
      return Container(
        key: const ValueKey('swr-error'),
        width: double.infinity,
        padding: padding,
        decoration: BoxDecoration(
          color: colorScheme.errorContainer,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Icon(
              Icons.cloud_off_rounded,
              size: 16,
              color: colorScheme.onErrorContainer,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '刷新失败：${state.refreshError}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: textStyle?.copyWith(
                  color: colorScheme.onErrorContainer,
                ),
              ),
            ),
            if (onRetry != null)
              ThudoButton(
                variant: FButtonVariant.ghost,
                size: FButtonSizeVariant.sm,
                onPress: onRetry,
                child: Text(
                  '重试',
                  style: TextStyle(color: colorScheme.onErrorContainer),
                ),
              ),
            if (onDismissError != null)
              ThudoIconButton(
                onPressed: onDismissError,
                tooltip: '关闭',
                icon: Icon(
                  Icons.close_rounded,
                  size: 16,
                  color: colorScheme.onErrorContainer,
                ),
              ),
          ],
        ),
      );
    }

    if (state.isRefreshing) {
      final cacheLabel = state.isFromCache
          ? state.formatFreshnessLabel(now: now)
          : '';
      return Container(
        key: const ValueKey('swr-refreshing'),
        width: double.infinity,
        padding: padding,
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            const ThudoActivityIndicator(size: 14, label: '正在刷新'),
            const SizedBox(width: 8),
            Text(
              '正在刷新…',
              style: textStyle?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            if (cacheLabel.isNotEmpty) ...[
              const Spacer(),
              Text(
                '上次更新于 $cacheLabel',
                style: textStyle?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      );
    }

    if (state.isFromCache) {
      final cacheLabel = state.formatFreshnessLabel(now: now);
      return Container(
        key: const ValueKey('swr-cache'),
        width: double.infinity,
        padding: padding,
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Icon(
              Icons.schedule_rounded,
              size: 15,
              color: colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                '上次更新于 $cacheLabel',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textStyle?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            if (onRetry != null)
              ThudoButton(
                variant: FButtonVariant.ghost,
                size: FButtonSizeVariant.sm,
                onPress: onRetry,
                child: const Text('刷新'),
              ),
          ],
        ),
      );
    }

    return null;
  }
}
