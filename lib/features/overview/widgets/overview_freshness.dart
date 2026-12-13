import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../../../core/core.dart'
    show
        ThudoCardHeaderInfoIcon,
        ThudoCardHeaderStatusPill,
        ThudoIconButton,
        ThudoTappable;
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
  final generated = generatedAt == null ? null : campusWallTime(generatedAt);
  return [
    scope,
    source == OverviewSource.cache ? '本地缓存' : '在线数据',
    if (generated != null) '${DateFormat('M月d日 HH:mm').format(generated)} 更新',
    if (generated != null) '北京时间',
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
    final recency = overviewRecency(generatedAt, now: now);
    final stale = freshness == OverviewFreshness.stale;
    final alert = hasError || stale || overviewRecencyIsAged(recency);
    final accent = alert ? scheme.tertiary : scheme.onSurfaceVariant;
    final tag = showTag ? overviewRecencyTag(recency) : null;
    final detail = overviewFreshnessDetail(
      scope: scope,
      source: source,
      freshness: freshness,
      generatedAt: generatedAt,
      now: now,
    );
    final statusIconData = (hasError || stale)
        ? Icons.error_outline
        : switch (source) {
            OverviewSource.cache => Icons.history,
            OverviewSource.live => Icons.info_outline,
            OverviewSource.unknown => Icons.help_outline,
          };

    if (onTap != null) {
      final resolvedTooltip = tooltip ?? detail;
      if (tag == null) {
        return ThudoIconButton(
          tooltip: resolvedTooltip,
          onPressed: onTap,
          icon: Icon(statusIconData, size: 18, color: accent),
        );
      }
      final dotColor = alert
          ? scheme.tertiary
          : source == OverviewSource.live
          ? scheme.primary
          : scheme.onSurfaceVariant.withValues(alpha: 0.5);
      return Tooltip(
        message: resolvedTooltip,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: ThudoTappable(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  ThudoCardHeaderStatusPill(
                    label: tag,
                    dotColor: dotColor,
                    textColor: accent,
                  ),
                  const SizedBox(width: 4),
                  Icon(statusIconData, size: 15, color: accent),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final infoIcon = ThudoCardHeaderInfoIcon(
      message: detail,
      icon: Icon(statusIconData, size: 15, color: accent),
    );
    if (tag == null) {
      return infoIcon;
    }
    final dotColor = alert
        ? scheme.tertiary
        : source == OverviewSource.live
        ? scheme.primary
        : scheme.onSurfaceVariant.withValues(alpha: 0.5);
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Tooltip(
          message: detail,
          triggerMode: TooltipTriggerMode.tap,
          child: ThudoCardHeaderStatusPill(
            label: tag,
            dotColor: dotColor,
            textColor: accent,
          ),
        ),
        const SizedBox(width: 2),
        infoIcon,
      ],
    );
  }
}
