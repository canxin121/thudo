import 'package:flutter/foundation.dart';

/// Presentation only. Persistence and validation are owned by Rust and scoped
/// to the last verified account, never by a device-wide Flutter preferences key.
@immutable
class DashboardPreferences {
  const DashboardPreferences({
    this.compact = false,
    this.autoRefresh = true,
    this.preload = true,
    this.sectionOrder = const ['schedule', 'todos', 'services'],
    this.hiddenSections = const [],
    this.pinnedServices = const [
      'learn',
      'registrar',
      'electricity',
      'campus_card',
      'info',
      'library',
    ],
  });
  final bool compact;
  final bool autoRefresh;
  final bool preload;
  final List<String> sectionOrder;
  final List<String> hiddenSections;
  final List<String> pinnedServices;

  DashboardPreferences copyWith({
    bool? compact,
    bool? autoRefresh,
    bool? preload,
    List<String>? sectionOrder,
    List<String>? hiddenSections,
    List<String>? pinnedServices,
  }) => DashboardPreferences(
    compact: compact ?? this.compact,
    autoRefresh: autoRefresh ?? this.autoRefresh,
    preload: preload ?? this.preload,
    sectionOrder: List.unmodifiable(sectionOrder ?? this.sectionOrder),
    hiddenSections: List.unmodifiable(hiddenSections ?? this.hiddenSections),
    pinnedServices: List.unmodifiable(pinnedServices ?? this.pinnedServices),
  );
}

abstract interface class ExperienceRuntimeGateway {
  Future<DashboardPreferences> loadExperiencePreferences();
  Future<DashboardPreferences> saveExperiencePreferences(
    DashboardPreferences value,
  );
}

abstract interface class WorkspacePrefetchRuntimeGateway {
  /// One lightweight, read-only target. No full-semester scan, independent
  /// login, payment, reservation, disconnect or verification-code request.
  Future<void> prefetchCourses();
  void cancelQueuedPrefetch();
}

@immutable
sealed class GlanceVisualSpec {
  const GlanceVisualSpec();
}

@immutable
final class GlanceSparklineSpec extends GlanceVisualSpec {
  const GlanceSparklineSpec({
    required this.points,
    this.warningThreshold,
    required this.isWarning,
  });

  final List<double> points;
  final double? warningThreshold;
  final bool isWarning;
}

@immutable
final class GlanceThresholdBarSpec extends GlanceVisualSpec {
  const GlanceThresholdBarSpec({
    required this.value,
    required this.maxValue,
    required this.warningThreshold,
    this.cautionThreshold,
    required this.isWarning,
  });

  final double value;
  final double maxValue;
  final double warningThreshold;
  final double? cautionThreshold;
  final bool isWarning;
}

@immutable
final class GlanceDonutSpec extends GlanceVisualSpec {
  const GlanceDonutSpec({
    required this.ratio,
    required this.centerLabel,
    this.tone,
  });

  final double ratio;
  final String centerLabel;

  /// Optional semantic tone string: `'success'`, `'warning'`, `'danger'`,
  /// `'primary'`, `'info'`, or `'neutral'`.
  final String? tone;
}

@immutable
final class GlanceBarItem {
  const GlanceBarItem({
    required this.label,
    required this.ratio,
    required this.valueLabel,
  });

  final String label;
  final double ratio;
  final String valueLabel;
}

@immutable
final class GlanceMultiBarSpec extends GlanceVisualSpec {
  const GlanceMultiBarSpec({required this.items, this.badgeText});

  final List<GlanceBarItem> items;
  final String? badgeText;
}

@immutable
final class GlanceDotMatrixSpec extends GlanceVisualSpec {
  const GlanceDotMatrixSpec({required this.states, this.legendText});

  /// Machine or slot states: `'idle'`, `'working'`, `'error'`, `'offline'`.
  final List<String> states;
  final String? legendText;
}

@immutable
final class GlanceArcGaugeSpec extends GlanceVisualSpec {
  const GlanceArcGaugeSpec({
    required this.value,
    required this.maxValue,
    required this.centerText,
    this.chipText,
    this.chipWarning = false,
  });

  final double value;
  final double maxValue;
  final String centerText;
  final String? chipText;
  final bool chipWarning;
}

@immutable
final class GlanceCourseDotsSpec extends GlanceVisualSpec {
  const GlanceCourseDotsSpec({
    required this.courseKeys,
    this.extraCount = 0,
    this.badgeText,
  });

  final List<String> courseKeys;
  final int extraCount;
  final String? badgeText;
}

@immutable
final class GlancePulseSpec extends GlanceVisualSpec {
  const GlancePulseSpec({
    required this.online,
    required this.statusLabel,
    this.ratio,
  });

  final bool online;
  final String statusLabel;
  final double? ratio;
}

@immutable
final class GlanceEventBadgeSpec extends GlanceVisualSpec {
  const GlanceEventBadgeSpec({
    required this.topLabel,
    required this.mainLabel,
    this.chipLabel,
    this.highlight = false,
  });

  final String topLabel;
  final String mainLabel;
  final String? chipLabel;
  final bool highlight;
}

@immutable
final class GlanceChipsSpec extends GlanceVisualSpec {
  const GlanceChipsSpec({required this.chips, this.headerChip});

  final List<String> chips;
  final String? headerChip;
}

/// Small presentation projection of a validated Rust response. No separate
/// business-data cache is created here; original provenance travels with it.
@immutable
class ServiceGlanceData {
  const ServiceGlanceData({
    required this.headline,
    required this.detail,
    required this.source,
    required this.status,
    required this.generatedAt,
    this.visualSpec,
  });
  final String headline;
  final String detail;
  final String source;
  final String status;
  final String generatedAt;
  final GlanceVisualSpec? visualSpec;

  ServiceGlanceData copyWith({
    String? headline,
    String? detail,
    String? source,
    String? status,
    String? generatedAt,
    GlanceVisualSpec? visualSpec,
  }) => ServiceGlanceData(
    headline: headline ?? this.headline,
    detail: detail ?? this.detail,
    source: source ?? this.source,
    status: status ?? this.status,
    generatedAt: generatedAt ?? this.generatedAt,
    visualSpec: visualSpec ?? this.visualSpec,
  );
}

abstract interface class HomepageGlanceRuntimeGateway {
  Future<ServiceGlanceData> loadServiceGlance(String serviceId);
}

abstract interface class SwrGlanceRuntimeGateway
    implements HomepageGlanceRuntimeGateway {
  Future<ServiceGlanceData?> peekServiceGlance(String serviceId);
  Future<ServiceGlanceData> refreshServiceGlance(String serviceId);
}

/// Normalizes a `usereg` (网络自助) glance payload to focus on monthly traffic
/// usage and plan status instead of a meaningless `余额 0.00` warning.
///
/// Campus network usage for Tsinghua students is free, so `account_balance` is
/// normally `0.00`. This helper both shapes fresh Rust `load_network_glance`
/// outputs and upgrades legacy cached glance entries stored before the change.
ServiceGlanceData normalizeUseregGlanceData(ServiceGlanceData data) {
  final rawHeadline = data.headline.trim();
  final rawDetail = data.detail.trim();
  final combined = '$rawHeadline · $rawDetail';

  final trafficMatch = RegExp(
    r'已用\s*(\d+(?:\.\d+)?)\s*(TB|GB|MB|KB|T|G|M|K|B)\b',
    caseSensitive: false,
  ).firstMatch(combined);

  String? formattedTraffic;
  if (trafficMatch != null) {
    final amountText = trafficMatch.group(1)!;
    final rawUnit = trafficMatch.group(2)!.toUpperCase();
    final unit = switch (rawUnit) {
      'T' => 'TB',
      'G' => 'GB',
      'M' => 'MB',
      'K' => 'KB',
      _ => rawUnit,
    };
    final amount = double.tryParse(amountText);
    final prettyAmount = amount == null
        ? amountText
        : amount
              .toStringAsFixed(amount == amount.roundToDouble() ? 0 : 2)
              .replaceFirst(RegExp(r'\.?0+$'), '');
    formattedTraffic = '已用 $prettyAmount $unit';
  }

  String? planLabel;
  String? onlineLabel;
  for (final segment in rawDetail.split('·')) {
    final part = segment.trim();
    if (part.isEmpty ||
        part.contains('已用') ||
        part.contains('余额') ||
        part == '校园网免费') {
      continue;
    }
    if (RegExp(r'\d+\s*(?:台|个设备|在线)').hasMatch(part)) {
      onlineLabel ??= part;
    } else {
      planLabel ??= part;
    }
  }

  final isBalanceHeadline = rawHeadline.contains('余额');
  if (formattedTraffic != null &&
      (isBalanceHeadline || data.visualSpec is GlanceThresholdBarSpec)) {
    final chips = <String>[
      ?planLabel,
      ?onlineLabel,
      '校园网免费',
    ];
    return ServiceGlanceData(
      headline: formattedTraffic,
      detail: chips.join(' · '),
      source: data.source,
      status: data.status,
      generatedAt: data.generatedAt,
      visualSpec: GlanceChipsSpec(chips: chips),
    );
  }

  if (isBalanceHeadline) {
    final balMatch = RegExp(r'(\d+(?:\.\d+)?)').firstMatch(rawHeadline);
    final bal = balMatch == null ? null : double.tryParse(balMatch.group(1)!);
    if (bal == null || bal <= 0.005) {
      final chips = <String>[
        ?planLabel,
        ?onlineLabel,
        '免计费',
      ];
      return ServiceGlanceData(
        headline: '校园网免费',
        detail: [
          ?planLabel,
          ?onlineLabel,
          if (planLabel == null && onlineLabel == null) '校园网自助',
        ].join(' · '),
        source: data.source,
        status: data.status,
        generatedAt: data.generatedAt,
        visualSpec: GlanceChipsSpec(chips: chips),
      );
    }
  }

  if (data.visualSpec is GlanceThresholdBarSpec) {
    final chips = <String>[
      ?planLabel,
      ?onlineLabel,
    ];
    return ServiceGlanceData(
      headline: data.headline,
      detail: data.detail,
      source: data.source,
      status: data.status,
      generatedAt: data.generatedAt,
      visualSpec: chips.isEmpty ? null : GlanceChipsSpec(chips: chips),
    );
  }

  return data;
}
