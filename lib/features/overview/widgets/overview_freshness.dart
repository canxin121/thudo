import 'package:material_ui/material_ui.dart';

import '../../../core/utils/relative_time.dart';

import '../../../core/core.dart'
    show
        ThudoCardHeaderInfoIcon,
        ThudoCardHeaderStatusPill,
        ThudoIconButton,
        ThudoTappable,
        ThudoThemeExtension;
import '../../../data/campus_clock.dart';
import '../overview_data.dart';

/// How old the payload Flutter received is, expressed in campus wall-clock
/// terms.
///
/// Rust publishes only `source`/`status` across the bridge: `saved_at` and any
/// age in seconds never reach Flutter.  The card-level "recent vs. too old"
/// distinction is therefore derived from the payload timestamp the runtime
/// does publish, and stays silent when that timestamp is missing instead of
/// claiming a freshness the app cannot know.
enum OverviewRecency { today, yesterday, earlier, unknown }

OverviewRecency overviewRecency(DateTime? generatedAt, {DateTime? now}) {
  if (generatedAt == null) return OverviewRecency.unknown;
  final generated = campusWallTime(generatedAt);
  final reference = campusWallTime(now ?? DateTime.now());
  final day = DateTime.utc(generated.year, generated.month, generated.day);
  final today = DateTime.utc(reference.year, reference.month, reference.day);
  final days = today.difference(day).inDays;
  if (days <= 0) return OverviewRecency.today;
  if (days == 1) return OverviewRecency.yesterday;
  return OverviewRecency.earlier;
}

bool overviewRecencyIsAged(OverviewRecency recency) =>
    recency == OverviewRecency.yesterday || recency == OverviewRecency.earlier;

/// Two-character tag for a card header.  `null` means "no timestamp to compare
/// against", so the card shows no recency word at all.
String? overviewRecencyTag(OverviewRecency recency) => switch (recency) {
  OverviewRecency.today => '今天',
  OverviewRecency.yesterday => '昨天',
  OverviewRecency.earlier => '较旧',
  OverviewRecency.unknown => null,
};

/// Full wording behind the tap tooltip: which data, where it came from, when it
/// was produced, and whether that counts as old.
String overviewFreshnessDetail({
  required String scope,
  required OverviewSource source,
  required OverviewFreshness freshness,
  DateTime? generatedAt,
  DateTime? now,
}) {
  if (source == OverviewSource.unknown) {
    return '$scope · 数据来源未确认';
  }
  final recency = overviewRecency(generatedAt, now: now);
  final relativeAge = generatedAt == null
      ? null
      : formatRelativeCacheAge(generatedAt, now: now);
  return [
    scope,
    source == OverviewSource.cache ? '本地缓存' : '在线数据',
    if (relativeAge != null) '$relativeAge 更新',
    if (freshness == OverviewFreshness.stale)
      '内容可能已变化'
    else if (overviewRecencyIsAged(recency))
      '数据较早，可刷新',
  ].join(' · ');
}

/// Card-level source and freshness marker.  The icon opens the full wording on
/// tap; the short tag carries the recency verdict where the card has room.
class OverviewFreshnessBadge extends StatelessWidget {
  const OverviewFreshnessBadge({
    super.key,
    required this.scope,
    required this.source,
    required this.freshness,
    this.generatedAt,
    this.now,
    this.showTag = true,
    this.hasError = false,
    this.onTap,
    this.tooltip,
  });

  /// Names the data this marker describes, for example `课程` or `作业`.
  final String scope;
  final OverviewSource source;
  final OverviewFreshness freshness;
  final DateTime? generatedAt;
  final DateTime? now;
  final bool showTag;
  final bool hasError;
  final VoidCallback? onTap;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tokens = Theme.of(context).extension<ThudoThemeExtension>();
    final danger = tokens?.danger ?? scheme.error;
    final success = tokens?.success ?? scheme.primary;
    final referenceNow = now ?? DateTime.now();
    final recency = overviewRecency(generatedAt, now: referenceNow);
    final cacheExpired =
        source == OverviewSource.cache &&
        generatedAt != null &&
        referenceNow.difference(generatedAt!).inMinutes >= 15;
    final stale =
        freshness == OverviewFreshness.stale ||
        overviewRecencyIsAged(recency) ||
        cacheExpired;
    final alert = hasError || stale;
    final accent = alert ? danger : scheme.onSurfaceVariant;
    final relativeAge = generatedAt == null
        ? ''
        : formatRelativeCacheAge(generatedAt!, now: referenceNow);
    final String? pillLabel;
    if (!showTag) {
      pillLabel = null;
    } else if (hasError) {
      pillLabel = '刷新失败';
    } else if (stale) {
      pillLabel = relativeAge.isNotEmpty ? '过期 $relativeAge' : '已过期';
    } else if (source == OverviewSource.live) {
      pillLabel = relativeAge.isNotEmpty ? '在线 $relativeAge' : '在线';
    } else if (source == OverviewSource.cache) {
      pillLabel = relativeAge.isNotEmpty ? '缓存 $relativeAge' : '缓存';
    } else {
      pillLabel = null;
    }
    final detail = overviewFreshnessDetail(
      scope: scope,
      source: source,
      freshness: stale ? OverviewFreshness.stale : freshness,
      generatedAt: generatedAt,
      now: referenceNow,
    );
    final statusIconData = alert
        ? Icons.error_outline
        : switch (source) {
            OverviewSource.cache => Icons.history,
            OverviewSource.live => Icons.info_outline,
            OverviewSource.unknown => Icons.help_outline,
          };
    final dotColor = alert
        ? danger
        : source == OverviewSource.live
        ? success
        : scheme.onSurfaceVariant.withValues(alpha: 0.6);

    if (onTap != null) {
      final resolvedTooltip = tooltip ?? detail;
      if (pillLabel == null) {
        return ThudoIconButton(
          tooltip: resolvedTooltip,
          onPressed: onTap,
          icon: Icon(statusIconData, size: 18, color: accent),
        );
      }
      return Tooltip(
        message: resolvedTooltip,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: ThudoTappable(
            onTap: onTap,
            child: ThudoCardHeaderStatusPill(
              label: pillLabel,
              dotColor: dotColor,
              textColor: accent,
              isStale: alert,
            ),
          ),
        ),
      );
    }

    if (pillLabel == null) {
      return ThudoCardHeaderInfoIcon(
        message: detail,
        icon: Icon(statusIconData, size: 15, color: accent),
      );
    }
    return Tooltip(
      message: tooltip ?? detail,
      triggerMode: TooltipTriggerMode.tap,
      child: ThudoCardHeaderStatusPill(
        label: pillLabel,
        dotColor: dotColor,
        textColor: accent,
        isStale: alert,
      ),
    );
  }
}
