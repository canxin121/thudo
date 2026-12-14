import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/campus_clock.dart';

/// App Group shared between the main app and iOS/macOS WidgetKit extensions.
const String kThudoWidgetAppGroupId = 'group.io.github.canxin121.thudo';

/// Shared storage key written via `WidgetsKit.saveWidgetData<String>`.
const String kThudoWidgetSnapshotKey = 'thudo_widget_snapshot_v1';

/// Home-relative directory on macOS where the main app writes a mirror of the
/// non-sensitive widget display snapshot so the sandboxed `ThudoWidgets.appex`
/// can read it even in ad-hoc / direct-distribution builds where macOS blocks
/// non-TeamID-prefixed App Group containers.
const String kThudoMacOsWidgetSnapshotDirRelativePath =
    'Library/Application Support/io.github.canxin121.thudo/widget';

/// File name for the macOS shared widget snapshot mirror.
const String kThudoMacOsWidgetSnapshotFileName =
    '$kThudoWidgetSnapshotKey.json';

/// Home-relative file path for the macOS shared widget snapshot mirror.
const String kThudoMacOsWidgetSnapshotRelativePath =
    '$kThudoMacOsWidgetSnapshotDirRelativePath/$kThudoMacOsWidgetSnapshotFileName';

/// Wire schema version for [ThudoWidgetSnapshot].
const int kThudoWidgetSnapshotVersion = 1;

/// Default staleness windows (in seconds) matching the cross-platform contract.
const int kThudoScheduleStaleAfterSec = 604800; // 7 days
const int kThudoTodosStaleAfterSec = 14400; // 4 hours
const int kThudoCampusStatusStaleAfterSec = 43200; // 12 hours
const int kThudoLaundryStaleAfterSec = 900; // 15 minutes
const int kThudoTunetStaleAfterSec = 3600; // 1 hour
const int kThudoLearnUpdatesStaleAfterSec = 7200; // 2 hours

/// Default low-electricity threshold (kWh) when not explicitly overridden.
const double kThudoDefaultElectricityLowThreshold = 20.0;

/// Default low-campus-card balance threshold (CNY) when not explicitly overridden.
const double kThudoDefaultCampusCardLowThreshold = 30.0;

/// The ten home-screen / desktop widgets supported by THUdo.
enum ThudoWidgetKind {
  schedule(
    androidProviderName:
        'io.github.canxin121.thudo.widget.ThudoScheduleWidgetProvider',
    appleKindName: 'ThudoScheduleWidget',
    deepLinkTarget: 'schedule',
    title: '今日课表',
    subtitle: '当前课程、下一节课与教室位置',
  ),
  todos(
    androidProviderName:
        'io.github.canxin121.thudo.widget.ThudoTodoWidgetProvider',
    appleKindName: 'ThudoTodoWidget',
    deepLinkTarget: 'todos',
    title: '待办与 DDL',
    subtitle: '近期截止作业与待办提醒',
  ),
  campusStatus(
    androidProviderName:
        'io.github.canxin121.thudo.widget.ThudoCampusStatusWidgetProvider',
    appleKindName: 'ThudoCampusStatusWidget',
    deepLinkTarget: 'campus_status',
    title: '校园状态',
    subtitle: '校园卡余额、宿舍电费与图书馆预约',
  ),
  overview(
    androidProviderName:
        'io.github.canxin121.thudo.widget.ThudoOverviewWidgetProvider',
    appleKindName: 'ThudoOverviewWidget',
    deepLinkTarget: 'overview',
    title: '校园概览',
    subtitle: '课表、待办与校园状态一屏速览',
  ),
  exam(
    androidProviderName:
        'io.github.canxin121.thudo.widget.ThudoExamWidgetProvider',
    appleKindName: 'ThudoExamWidget',
    deepLinkTarget: 'exam',
    title: '考试倒计时',
    subtitle: '近期考试倒计时与考场位置',
  ),
  termProgress(
    androidProviderName:
        'io.github.canxin121.thudo.widget.ThudoTermProgressWidgetProvider',
    appleKindName: 'ThudoTermProgressWidget',
    deepLinkTarget: 'calendar',
    title: '学期进度',
    subtitle: '当前教学周与学期完成进度',
  ),
  laundry(
    androidProviderName:
        'io.github.canxin121.thudo.widget.ThudoLaundryWidgetProvider',
    appleKindName: 'ThudoLaundryWidget',
    deepLinkTarget: 'laundry',
    title: '宿舍洗衣机',
    subtitle: '宿舍楼空闲洗衣机与烘干机状态',
  ),
  tunet(
    androidProviderName:
        'io.github.canxin121.thudo.widget.ThudoTunetWidgetProvider',
    appleKindName: 'ThudoTunetWidget',
    deepLinkTarget: 'tunet',
    title: '校园网流量',
    subtitle: '本月已用流量、账户余额与在线设备',
  ),
  learnUpdates(
    androidProviderName:
        'io.github.canxin121.thudo.widget.ThudoLearnUpdatesWidgetProvider',
    appleKindName: 'ThudoLearnUpdatesWidget',
    deepLinkTarget: 'learn',
    title: '学堂新动态',
    subtitle: '网络学堂最新公告、作业与课件动态',
  ),
  quickLaunch(
    androidProviderName:
        'io.github.canxin121.thudo.widget.ThudoQuickLaunchWidgetProvider',
    appleKindName: 'ThudoQuickLaunchWidget',
    deepLinkTarget: 'overview',
    title: '快捷启动栏',
    subtitle: '一键直达常用校园服务入口',
  );

  const ThudoWidgetKind({
    required this.androidProviderName,
    required this.appleKindName,
    required this.deepLinkTarget,
    required this.title,
    required this.subtitle,
  });

  final String androidProviderName;
  final String appleKindName;
  final String deepLinkTarget;
  final String title;
  final String subtitle;

  Uri get deepLinkUri => Uri(
    scheme: 'thudo',
    host: 'widget',
    path: '/open',
    queryParameters: {'target': deepLinkTarget},
  );
}

enum ThudoWidgetAuthState {
  authenticated('authenticated'),
  expired('expired'),
  signedOut('signed_out'),
  secondFactor('second_factor');

  const ThudoWidgetAuthState(this.wireValue);

  final String wireValue;

  static ThudoWidgetAuthState fromWire(String? value) => switch (value) {
    'authenticated' => ThudoWidgetAuthState.authenticated,
    'expired' => ThudoWidgetAuthState.expired,
    'second_factor' => ThudoWidgetAuthState.secondFactor,
    _ => ThudoWidgetAuthState.signedOut,
  };
}

enum ThudoWidgetDataSource {
  live('live'),
  cache('cache'),
  unavailable('unavailable');

  const ThudoWidgetDataSource(this.wireValue);

  final String wireValue;

  static ThudoWidgetDataSource fromWire(String? value) => switch (value) {
    'live' => ThudoWidgetDataSource.live,
    'cache' => ThudoWidgetDataSource.cache,
    _ => ThudoWidgetDataSource.unavailable,
  };
}

enum ThudoWidgetOpenTarget {
  schedule('schedule'),
  todos('todos'),
  campusStatus('campus_status'),
  overview('overview'),
  auth('auth'),
  exam('exam'),
  calendar('calendar'),
  laundry('laundry'),
  tunet('tunet'),
  learn('learn'),
  library('library'),
  classrooms('classrooms'),
  campusCard('campus_card'),
  electricity('electricity');

  const ThudoWidgetOpenTarget(this.wireValue);

  final String wireValue;

  static ThudoWidgetOpenTarget? fromWire(String? value) => switch (value) {
    'schedule' => ThudoWidgetOpenTarget.schedule,
    'todos' => ThudoWidgetOpenTarget.todos,
    'campus_status' => ThudoWidgetOpenTarget.campusStatus,
    'overview' => ThudoWidgetOpenTarget.overview,
    'auth' => ThudoWidgetOpenTarget.auth,
    'exam' => ThudoWidgetOpenTarget.exam,
    'calendar' => ThudoWidgetOpenTarget.calendar,
    'laundry' => ThudoWidgetOpenTarget.laundry,
    'tunet' => ThudoWidgetOpenTarget.tunet,
    'learn' => ThudoWidgetOpenTarget.learn,
    'library' => ThudoWidgetOpenTarget.library,
    'classrooms' => ThudoWidgetOpenTarget.classrooms,
    'campus_card' => ThudoWidgetOpenTarget.campusCard,
    'electricity' => ThudoWidgetOpenTarget.electricity,
    _ => null,
  };
}

enum ThudoWidgetRefreshScope {
  all('all'),
  schedule('schedule'),
  todos('todos'),
  campusStatus('campus_status'),
  exam('exam'),
  laundry('laundry'),
  tunet('tunet'),
  learnUpdates('learn_updates');

  const ThudoWidgetRefreshScope(this.wireValue);

  final String wireValue;

  static ThudoWidgetRefreshScope fromWire(String? value) => switch (value) {
    'schedule' => ThudoWidgetRefreshScope.schedule,
    'todos' => ThudoWidgetRefreshScope.todos,
    'campus_status' => ThudoWidgetRefreshScope.campusStatus,
    'exam' => ThudoWidgetRefreshScope.exam,
    'laundry' => ThudoWidgetRefreshScope.laundry,
    'tunet' => ThudoWidgetRefreshScope.tunet,
    'learn_updates' => ThudoWidgetRefreshScope.learnUpdates,
    _ => ThudoWidgetRefreshScope.all,
  };
}

/// User-customizable appearance, privacy, content, and refresh preferences
/// synced verbatim to Android and Apple native widgets.
@immutable
class ThudoWidgetConfig {
  const ThudoWidgetConfig({
    this.themeStyle = 'system',
    this.accentPreset = 'purple',
    this.density = 'standard',
    this.backgroundOpacity = 100,
    this.hideSensitiveAmounts = false,
    this.showCourseLocation = true,
    this.showTomorrowPreview = true,
    this.showSyncTimestamp = true,
    this.showRefreshButton = true,
    this.ddlUrgentHours = 24,
    this.electricityLowThreshold = kThudoDefaultElectricityLowThreshold,
    this.campusCardLowThreshold = kThudoDefaultCampusCardLowThreshold,
    this.desktopRefreshMinutes = 20,
    this.campusStatusSlots = defaultCampusStatusSlots,
    this.quickLaunchTargets = defaultQuickLaunchTargets,
  });

  static const List<String> allowedThemeStyles = [
    'system',
    'light',
    'dark',
    'tsinghua_purple',
    'high_contrast',
  ];

  static const List<String> allowedAccentPresets = [
    'purple',
    'cyan',
    'green',
    'amber',
    'slate',
  ];

  static const List<String> allowedDensities = [
    'compact',
    'standard',
    'relaxed',
  ];

  static const List<int> allowedBackgroundOpacities = [100, 90, 80];

  static const List<int> allowedDdlUrgentHours = [12, 24, 48];

  static const List<int> allowedDesktopRefreshMinutes = [15, 20, 30, 60];

  static const List<String> allowedCampusStatusSlots = [
    'electricity',
    'campus_card',
    'library',
    'tunet',
    'laundry',
    'thos',
  ];

  static const List<String> defaultCampusStatusSlots = [
    'electricity',
    'campus_card',
    'library',
    'tunet',
  ];

  static const List<String> allowedQuickLaunchTargets = [
    'schedule',
    'todos',
    'library',
    'classrooms',
    'laundry',
    'electricity',
    'learn',
    'tunet',
    'campus_card',
  ];

  static const List<String> defaultQuickLaunchTargets = [
    'library',
    'classrooms',
    'laundry',
    'electricity',
  ];

  final String themeStyle;
  final String accentPreset;
  final String density;
  final int backgroundOpacity;
  final bool hideSensitiveAmounts;
  final bool showCourseLocation;
  final bool showTomorrowPreview;
  final bool showSyncTimestamp;
  final bool showRefreshButton;
  final int ddlUrgentHours;
  final double electricityLowThreshold;
  final double campusCardLowThreshold;
  final int desktopRefreshMinutes;
  final List<String> campusStatusSlots;
  final List<String> quickLaunchTargets;

  Map<String, Object?> toJson() => {
    'themeStyle': themeStyle,
    'accentPreset': accentPreset,
    'density': density,
    'backgroundOpacity': backgroundOpacity,
    'hideSensitiveAmounts': hideSensitiveAmounts,
    'showCourseLocation': showCourseLocation,
    'showTomorrowPreview': showTomorrowPreview,
    'showSyncTimestamp': showSyncTimestamp,
    'showRefreshButton': showRefreshButton,
    'ddlUrgentHours': ddlUrgentHours,
    'electricityLowThreshold': electricityLowThreshold,
    'campusCardLowThreshold': campusCardLowThreshold,
    'desktopRefreshMinutes': desktopRefreshMinutes,
    'campusStatusSlots': List<String>.of(campusStatusSlots),
    'quickLaunchTargets': List<String>.of(quickLaunchTargets),
  };

  factory ThudoWidgetConfig.fromJson(Map<String, dynamic> json) {
    final rawThemeStyle = _asString(json['themeStyle'], fallback: 'system');
    final rawAccent = _asString(json['accentPreset'], fallback: 'purple');
    final rawDensity = _asString(json['density'], fallback: 'standard');
    final rawOpacity = _asInt(json['backgroundOpacity'], fallback: 100);
    final rawDdlHours = _asInt(json['ddlUrgentHours'], fallback: 24);
    final rawRefreshMin = _asInt(json['desktopRefreshMinutes'], fallback: 20);
    final rawElecThreshold =
        _asNullableDouble(json['electricityLowThreshold']) ??
        kThudoDefaultElectricityLowThreshold;
    final rawCardThreshold =
        _asNullableDouble(json['campusCardLowThreshold']) ??
        kThudoDefaultCampusCardLowThreshold;

    final parsedSlots = _normalizeStringList(
      json['campusStatusSlots'],
      allowed: allowedCampusStatusSlots,
      fallback: defaultCampusStatusSlots,
      minLength: 2,
      maxLength: 4,
    );
    final parsedTargets = _normalizeStringList(
      json['quickLaunchTargets'],
      allowed: allowedQuickLaunchTargets,
      fallback: defaultQuickLaunchTargets,
      minLength: 1,
      maxLength: 4,
    );

    return ThudoWidgetConfig(
      themeStyle: allowedThemeStyles.contains(rawThemeStyle)
          ? rawThemeStyle
          : 'system',
      accentPreset: allowedAccentPresets.contains(rawAccent)
          ? rawAccent
          : 'purple',
      density: allowedDensities.contains(rawDensity) ? rawDensity : 'standard',
      backgroundOpacity: allowedBackgroundOpacities.contains(rawOpacity)
          ? rawOpacity
          : 100,
      hideSensitiveAmounts: json['hideSensitiveAmounts'] == true,
      showCourseLocation: json['showCourseLocation'] != false,
      showTomorrowPreview: json['showTomorrowPreview'] != false,
      showSyncTimestamp: json['showSyncTimestamp'] != false,
      showRefreshButton: json['showRefreshButton'] != false,
      ddlUrgentHours: allowedDdlUrgentHours.contains(rawDdlHours)
          ? rawDdlHours
          : 24,
      electricityLowThreshold: rawElecThreshold >= 0
          ? rawElecThreshold
          : kThudoDefaultElectricityLowThreshold,
      campusCardLowThreshold: rawCardThreshold >= 0
          ? rawCardThreshold
          : kThudoDefaultCampusCardLowThreshold,
      desktopRefreshMinutes: allowedDesktopRefreshMinutes.contains(rawRefreshMin)
          ? rawRefreshMin
          : 20,
      campusStatusSlots: List.unmodifiable(parsedSlots),
      quickLaunchTargets: List.unmodifiable(parsedTargets),
    );
  }

  ThudoWidgetConfig copyWith({
    String? themeStyle,
    String? accentPreset,
    String? density,
    int? backgroundOpacity,
    bool? hideSensitiveAmounts,
    bool? showCourseLocation,
    bool? showTomorrowPreview,
    bool? showSyncTimestamp,
    bool? showRefreshButton,
    int? ddlUrgentHours,
    double? electricityLowThreshold,
    double? campusCardLowThreshold,
    int? desktopRefreshMinutes,
    List<String>? campusStatusSlots,
    List<String>? quickLaunchTargets,
  }) {
    return ThudoWidgetConfig(
      themeStyle: themeStyle ?? this.themeStyle,
      accentPreset: accentPreset ?? this.accentPreset,
      density: density ?? this.density,
      backgroundOpacity: backgroundOpacity ?? this.backgroundOpacity,
      hideSensitiveAmounts: hideSensitiveAmounts ?? this.hideSensitiveAmounts,
      showCourseLocation: showCourseLocation ?? this.showCourseLocation,
      showTomorrowPreview: showTomorrowPreview ?? this.showTomorrowPreview,
      showSyncTimestamp: showSyncTimestamp ?? this.showSyncTimestamp,
      showRefreshButton: showRefreshButton ?? this.showRefreshButton,
      ddlUrgentHours: ddlUrgentHours ?? this.ddlUrgentHours,
      electricityLowThreshold:
          electricityLowThreshold ?? this.electricityLowThreshold,
      campusCardLowThreshold:
          campusCardLowThreshold ?? this.campusCardLowThreshold,
      desktopRefreshMinutes:
          desktopRefreshMinutes ?? this.desktopRefreshMinutes,
      campusStatusSlots: campusStatusSlots == null
          ? this.campusStatusSlots
          : List.unmodifiable(campusStatusSlots),
      quickLaunchTargets: quickLaunchTargets == null
          ? this.quickLaunchTargets
          : List.unmodifiable(quickLaunchTargets),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ThudoWidgetConfig &&
          other.themeStyle == themeStyle &&
          other.accentPreset == accentPreset &&
          other.density == density &&
          other.backgroundOpacity == backgroundOpacity &&
          other.hideSensitiveAmounts == hideSensitiveAmounts &&
          other.showCourseLocation == showCourseLocation &&
          other.showTomorrowPreview == showTomorrowPreview &&
          other.showSyncTimestamp == showSyncTimestamp &&
          other.showRefreshButton == showRefreshButton &&
          other.ddlUrgentHours == ddlUrgentHours &&
          other.electricityLowThreshold == electricityLowThreshold &&
          other.campusCardLowThreshold == campusCardLowThreshold &&
          other.desktopRefreshMinutes == desktopRefreshMinutes &&
          listEquals(other.campusStatusSlots, campusStatusSlots) &&
          listEquals(other.quickLaunchTargets, quickLaunchTargets);

  @override
  int get hashCode => Object.hash(
    themeStyle,
    accentPreset,
    density,
    backgroundOpacity,
    hideSensitiveAmounts,
    showCourseLocation,
    showTomorrowPreview,
    showSyncTimestamp,
    showRefreshButton,
    ddlUrgentHours,
    electricityLowThreshold,
    campusCardLowThreshold,
    desktopRefreshMinutes,
    Object.hashAll(campusStatusSlots),
    Object.hashAll(quickLaunchTargets),
  );
}

/// Parsed deep-link intent originating from a home-screen / desktop widget.
@immutable
class ThudoWidgetDeepLink {
  const ThudoWidgetDeepLink._({
    required this.rawUri,
    this.openTarget,
    this.refreshScope,
  });

  final Uri rawUri;
  final ThudoWidgetOpenTarget? openTarget;
  final ThudoWidgetRefreshScope? refreshScope;

  bool get isOpen => openTarget != null;
  bool get isRefresh => refreshScope != null;

  static Uri openUri(ThudoWidgetOpenTarget target) => Uri(
    scheme: 'thudo',
    host: 'widget',
    path: '/open',
    queryParameters: {'target': target.wireValue},
  );

  static Uri refreshUri({
    ThudoWidgetRefreshScope scope = ThudoWidgetRefreshScope.all,
  }) => Uri(
    scheme: 'thudo',
    host: 'widget',
    path: '/refresh',
    queryParameters: {'scope': scope.wireValue},
  );

  static ThudoWidgetDeepLink? tryParse(Uri? uri) {
    if (uri == null || uri.scheme != 'thudo' || uri.host != 'widget') {
      return null;
    }
    final normalizedPath = uri.path.replaceAll(RegExp(r'^/+|/+$'), '');
    if (normalizedPath == 'open') {
      final target = ThudoWidgetOpenTarget.fromWire(
        uri.queryParameters['target'],
      );
      if (target == null) return null;
      return ThudoWidgetDeepLink._(rawUri: uri, openTarget: target);
    }
    if (normalizedPath == 'refresh') {
      final scope = ThudoWidgetRefreshScope.fromWire(
        uri.queryParameters['scope'] ?? uri.queryParameters['target'],
      );
      return ThudoWidgetDeepLink._(rawUri: uri, refreshScope: scope);
    }
    return null;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ThudoWidgetDeepLink &&
          other.openTarget == openTarget &&
          other.refreshScope == refreshScope &&
          other.rawUri == rawUri;

  @override
  int get hashCode => Object.hash(rawUri, openTarget, refreshScope);
}

/// Returns `true` when [fetchedAtMs] is missing, non-positive, or older than
/// [staleAfterSec] seconds relative to [now].
bool isStale(int? fetchedAtMs, int staleAfterSec, DateTime now) {
  if (fetchedAtMs == null || fetchedAtMs <= 0 || staleAfterSec <= 0) {
    return true;
  }
  final ageMs = now.millisecondsSinceEpoch - fetchedAtMs;
  if (ageMs < 0) return false;
  return ageMs > staleAfterSec * 1000;
}

/// Formats a [Color] into an uppercase `#RRGGBB` hex string for native widgets.
String colorToAccentHex(Color color) {
  final r = (color.r * 255.0).round().clamp(0, 255);
  final g = (color.g * 255.0).round().clamp(0, 255);
  final b = (color.b * 255.0).round().clamp(0, 255);
  return '#${r.toRadixString(16).padLeft(2, '0')}'
          '${g.toRadixString(16).padLeft(2, '0')}'
          '${b.toRadixString(16).padLeft(2, '0')}'
      .toUpperCase();
}

/// Formats an instant as `HH:mm` in campus wall time (UTC+8).
String formatCampusHm(DateTime instant) {
  final wall = campusWallTime(instant);
  final h = wall.hour.toString().padLeft(2, '0');
  final m = wall.minute.toString().padLeft(2, '0');
  return '$h:$m';
}

@immutable
class ThudoWidgetScheduleEvent {
  const ThudoWidgetScheduleEvent({
    required this.id,
    required this.title,
    required this.location,
    required this.kind,
    required this.startsAtMs,
    required this.endsAtMs,
    required this.startLabel,
    required this.endLabel,
    required this.accentHex,
  });

  final String id;
  final String title;
  final String location;
  final String kind;
  final int startsAtMs;
  final int endsAtMs;
  final String startLabel;
  final String endLabel;
  final String accentHex;

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'location': location,
    'kind': kind,
    'startsAtMs': startsAtMs,
    'endsAtMs': endsAtMs,
    'startLabel': startLabel,
    'endLabel': endLabel,
    'accentHex': accentHex,
  };

  factory ThudoWidgetScheduleEvent.fromJson(Map<String, dynamic> json) {
    return ThudoWidgetScheduleEvent(
      id: _asString(json['id']),
      title: _asString(json['title']),
      location: _asString(json['location']),
      kind: _asString(json['kind'], fallback: 'course'),
      startsAtMs: _asInt(json['startsAtMs']),
      endsAtMs: _asInt(json['endsAtMs']),
      startLabel: _asString(json['startLabel']),
      endLabel: _asString(json['endLabel']),
      accentHex: _asString(json['accentHex'], fallback: '#6A1B7A'),
    );
  }

  ThudoWidgetScheduleEvent copyWith({
    String? id,
    String? title,
    String? location,
    String? kind,
    int? startsAtMs,
    int? endsAtMs,
    String? startLabel,
    String? endLabel,
    String? accentHex,
  }) {
    return ThudoWidgetScheduleEvent(
      id: id ?? this.id,
      title: title ?? this.title,
      location: location ?? this.location,
      kind: kind ?? this.kind,
      startsAtMs: startsAtMs ?? this.startsAtMs,
      endsAtMs: endsAtMs ?? this.endsAtMs,
      startLabel: startLabel ?? this.startLabel,
      endLabel: endLabel ?? this.endLabel,
      accentHex: accentHex ?? this.accentHex,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ThudoWidgetScheduleEvent &&
          other.id == id &&
          other.title == title &&
          other.location == location &&
          other.kind == kind &&
          other.startsAtMs == startsAtMs &&
          other.endsAtMs == endsAtMs &&
          other.startLabel == startLabel &&
          other.endLabel == endLabel &&
          other.accentHex == accentHex;

  @override
  int get hashCode => Object.hash(
    id,
    title,
    location,
    kind,
    startsAtMs,
    endsAtMs,
    startLabel,
    endLabel,
    accentHex,
  );
}

@immutable
class ThudoWidgetScheduleSection {
  const ThudoWidgetScheduleSection({
    this.fetchedAtMs = 0,
    this.staleAfterSec = kThudoScheduleStaleAfterSec,
    this.source = ThudoWidgetDataSource.unavailable,
    this.events = const [],
  });

  final int fetchedAtMs;
  final int staleAfterSec;
  final ThudoWidgetDataSource source;
  final List<ThudoWidgetScheduleEvent> events;

  bool isStaleAt(DateTime now) => isStale(fetchedAtMs, staleAfterSec, now);

  Map<String, Object?> toJson() => {
    'fetchedAtMs': fetchedAtMs,
    'staleAfterSec': staleAfterSec,
    'source': source.wireValue,
    'events': [for (final event in events) event.toJson()],
  };

  factory ThudoWidgetScheduleSection.fromJson(Map<String, dynamic> json) {
    final rawEvents = json['events'];
    final events = <ThudoWidgetScheduleEvent>[];
    if (rawEvents is List) {
      for (final entry in rawEvents) {
        if (entry is Map) {
          events.add(
            ThudoWidgetScheduleEvent.fromJson(Map<String, dynamic>.from(entry)),
          );
        }
      }
    }
    return ThudoWidgetScheduleSection(
      fetchedAtMs: _asInt(json['fetchedAtMs']),
      staleAfterSec: _asInt(
        json['staleAfterSec'],
        fallback: kThudoScheduleStaleAfterSec,
      ),
      source: ThudoWidgetDataSource.fromWire(json['source'] as String?),
      events: List.unmodifiable(events),
    );
  }

  ThudoWidgetScheduleSection copyWith({
    int? fetchedAtMs,
    int? staleAfterSec,
    ThudoWidgetDataSource? source,
    List<ThudoWidgetScheduleEvent>? events,
  }) {
    return ThudoWidgetScheduleSection(
      fetchedAtMs: fetchedAtMs ?? this.fetchedAtMs,
      staleAfterSec: staleAfterSec ?? this.staleAfterSec,
      source: source ?? this.source,
      events: events == null ? this.events : List.unmodifiable(events),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ThudoWidgetScheduleSection &&
          other.fetchedAtMs == fetchedAtMs &&
          other.staleAfterSec == staleAfterSec &&
          other.source == source &&
          listEquals(other.events, events);

  @override
  int get hashCode =>
      Object.hash(fetchedAtMs, staleAfterSec, source, Object.hashAll(events));
}

@immutable
class ThudoWidgetTodoItem {
  const ThudoWidgetTodoItem({
    required this.title,
    required this.dueLabel,
    this.dueAtMs = 0,
    this.description = '',
    this.isCompleted = false,
  });

  final String title;
  final String dueLabel;
  final int dueAtMs;
  final String description;
  final bool isCompleted;

  bool get hasDeadline => dueAtMs > 0;

  Map<String, Object?> toJson() => {
    'title': title,
    'dueLabel': dueLabel,
    'dueAtMs': dueAtMs,
    'description': description,
    'isCompleted': isCompleted,
  };

  factory ThudoWidgetTodoItem.fromJson(Map<String, dynamic> json) {
    return ThudoWidgetTodoItem(
      title: _asString(json['title']),
      dueLabel: _asString(json['dueLabel']),
      dueAtMs: _asInt(json['dueAtMs']),
      description: _asString(json['description']),
      isCompleted: json['isCompleted'] == true,
    );
  }

  ThudoWidgetTodoItem copyWith({
    String? title,
    String? dueLabel,
    int? dueAtMs,
    String? description,
    bool? isCompleted,
  }) {
    return ThudoWidgetTodoItem(
      title: title ?? this.title,
      dueLabel: dueLabel ?? this.dueLabel,
      dueAtMs: dueAtMs ?? this.dueAtMs,
      description: description ?? this.description,
      isCompleted: isCompleted ?? this.isCompleted,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ThudoWidgetTodoItem &&
          other.title == title &&
          other.dueLabel == dueLabel &&
          other.dueAtMs == dueAtMs &&
          other.description == description &&
          other.isCompleted == isCompleted;

  @override
  int get hashCode =>
      Object.hash(title, dueLabel, dueAtMs, description, isCompleted);
}

@immutable
class ThudoWidgetTodosSection {
  const ThudoWidgetTodosSection({
    this.fetchedAtMs = 0,
    this.staleAfterSec = kThudoTodosStaleAfterSec,
    this.source = ThudoWidgetDataSource.unavailable,
    this.pendingCount = 0,
    this.items = const [],
  });

  final int fetchedAtMs;
  final int staleAfterSec;
  final ThudoWidgetDataSource source;
  final int pendingCount;
  final List<ThudoWidgetTodoItem> items;

  bool isStaleAt(DateTime now) => isStale(fetchedAtMs, staleAfterSec, now);

  Map<String, Object?> toJson() => {
    'fetchedAtMs': fetchedAtMs,
    'staleAfterSec': staleAfterSec,
    'source': source.wireValue,
    'pendingCount': pendingCount,
    'items': [for (final item in items) item.toJson()],
  };

  factory ThudoWidgetTodosSection.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    final items = <ThudoWidgetTodoItem>[];
    if (rawItems is List) {
      for (final entry in rawItems) {
        if (entry is Map) {
          items.add(
            ThudoWidgetTodoItem.fromJson(Map<String, dynamic>.from(entry)),
          );
        }
      }
    }
    return ThudoWidgetTodosSection(
      fetchedAtMs: _asInt(json['fetchedAtMs']),
      staleAfterSec: _asInt(
        json['staleAfterSec'],
        fallback: kThudoTodosStaleAfterSec,
      ),
      source: ThudoWidgetDataSource.fromWire(json['source'] as String?),
      pendingCount: _asInt(json['pendingCount']),
      items: List.unmodifiable(items),
    );
  }

  ThudoWidgetTodosSection copyWith({
    int? fetchedAtMs,
    int? staleAfterSec,
    ThudoWidgetDataSource? source,
    int? pendingCount,
    List<ThudoWidgetTodoItem>? items,
  }) {
    return ThudoWidgetTodosSection(
      fetchedAtMs: fetchedAtMs ?? this.fetchedAtMs,
      staleAfterSec: staleAfterSec ?? this.staleAfterSec,
      source: source ?? this.source,
      pendingCount: pendingCount ?? this.pendingCount,
      items: items == null ? this.items : List.unmodifiable(items),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ThudoWidgetTodosSection &&
          other.fetchedAtMs == fetchedAtMs &&
          other.staleAfterSec == staleAfterSec &&
          other.source == source &&
          other.pendingCount == pendingCount &&
          listEquals(other.items, items);

  @override
  int get hashCode => Object.hash(
    fetchedAtMs,
    staleAfterSec,
    source,
    pendingCount,
    Object.hashAll(items),
  );
}

@immutable
class ThudoWidgetLibraryBooking {
  const ThudoWidgetLibraryBooking({
    required this.title,
    required this.status,
    required this.startsAtMs,
    required this.endsAtMs,
    this.checkInDeadlineMs,
  });

  final String title;
  final String status;
  final int startsAtMs;
  final int endsAtMs;
  final int? checkInDeadlineMs;

  Map<String, Object?> toJson() => {
    'title': title,
    'status': status,
    'startsAtMs': startsAtMs,
    'endsAtMs': endsAtMs,
    'checkInDeadlineMs': checkInDeadlineMs,
  };

  factory ThudoWidgetLibraryBooking.fromJson(Map<String, dynamic> json) {
    return ThudoWidgetLibraryBooking(
      title: _asString(json['title']),
      status: _asString(json['status']),
      startsAtMs: _asInt(json['startsAtMs']),
      endsAtMs: _asInt(json['endsAtMs']),
      checkInDeadlineMs: _asNullableInt(json['checkInDeadlineMs']),
    );
  }

  ThudoWidgetLibraryBooking copyWith({
    String? title,
    String? status,
    int? startsAtMs,
    int? endsAtMs,
    int? checkInDeadlineMs,
    bool clearCheckInDeadline = false,
  }) {
    return ThudoWidgetLibraryBooking(
      title: title ?? this.title,
      status: status ?? this.status,
      startsAtMs: startsAtMs ?? this.startsAtMs,
      endsAtMs: endsAtMs ?? this.endsAtMs,
      checkInDeadlineMs: clearCheckInDeadline
          ? null
          : (checkInDeadlineMs ?? this.checkInDeadlineMs),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ThudoWidgetLibraryBooking &&
          other.title == title &&
          other.status == status &&
          other.startsAtMs == startsAtMs &&
          other.endsAtMs == endsAtMs &&
          other.checkInDeadlineMs == checkInDeadlineMs;

  @override
  int get hashCode =>
      Object.hash(title, status, startsAtMs, endsAtMs, checkInDeadlineMs);
}

@immutable
class ThudoWidgetCampusStatusSection {
  const ThudoWidgetCampusStatusSection({
    this.fetchedAtMs = 0,
    this.staleAfterSec = kThudoCampusStatusStaleAfterSec,
    this.campusCardBalance,
    double? campusCardBalanceNum,
    this.campusCardUpdatedAtMs,
    this.electricityRemain,
    double? electricityRemainNum,
    this.electricityLow = false,
    this.electricityUpdatedAtMs,
    this.libraryBooking,
    this.thosPendingCount,
    this.thosUpdatedAtMs,
  }) : campusCardBalanceNum = campusCardBalanceNum ?? campusCardBalance,
       electricityRemainNum = electricityRemainNum ?? electricityRemain;

  final int fetchedAtMs;
  final int staleAfterSec;
  final double? campusCardBalance;
  final double? campusCardBalanceNum;
  final int? campusCardUpdatedAtMs;
  final double? electricityRemain;
  final double? electricityRemainNum;
  final bool electricityLow;
  final int? electricityUpdatedAtMs;
  final ThudoWidgetLibraryBooking? libraryBooking;
  final int? thosPendingCount;
  final int? thosUpdatedAtMs;

  bool isStaleAt(DateTime now) => isStale(fetchedAtMs, staleAfterSec, now);

  Map<String, Object?> toJson() => {
    'fetchedAtMs': fetchedAtMs,
    'staleAfterSec': staleAfterSec,
    'campusCardBalance': campusCardBalance,
    'campusCardBalanceNum': campusCardBalanceNum,
    'campusCardUpdatedAtMs': campusCardUpdatedAtMs,
    'electricityRemain': electricityRemain,
    'electricityRemainNum': electricityRemainNum,
    'electricityLow': electricityLow,
    'electricityUpdatedAtMs': electricityUpdatedAtMs,
    'libraryBooking': libraryBooking?.toJson(),
    'thosPendingCount': thosPendingCount,
    'thosUpdatedAtMs': thosUpdatedAtMs,
  };

  factory ThudoWidgetCampusStatusSection.fromJson(Map<String, dynamic> json) {
    final rawBooking = json['libraryBooking'];
    final cardBalance =
        _asNullableDouble(json['campusCardBalance']) ??
        _asNullableDouble(json['campusCardBalanceNum']);
    final cardBalanceNum =
        _asNullableDouble(json['campusCardBalanceNum']) ?? cardBalance;
    final elecRemain =
        _asNullableDouble(json['electricityRemain']) ??
        _asNullableDouble(json['electricityRemainNum']);
    final elecRemainNum =
        _asNullableDouble(json['electricityRemainNum']) ?? elecRemain;
    return ThudoWidgetCampusStatusSection(
      fetchedAtMs: _asInt(json['fetchedAtMs']),
      staleAfterSec: _asInt(
        json['staleAfterSec'],
        fallback: kThudoCampusStatusStaleAfterSec,
      ),
      campusCardBalance: cardBalance,
      campusCardBalanceNum: cardBalanceNum,
      campusCardUpdatedAtMs: _asNullableInt(json['campusCardUpdatedAtMs']),
      electricityRemain: elecRemain,
      electricityRemainNum: elecRemainNum,
      electricityLow: json['electricityLow'] == true,
      electricityUpdatedAtMs: _asNullableInt(json['electricityUpdatedAtMs']),
      libraryBooking: rawBooking is Map
          ? ThudoWidgetLibraryBooking.fromJson(
              Map<String, dynamic>.from(rawBooking),
            )
          : null,
      thosPendingCount: _asNullableInt(json['thosPendingCount']),
      thosUpdatedAtMs: _asNullableInt(json['thosUpdatedAtMs']),
    );
  }

  ThudoWidgetCampusStatusSection copyWith({
    int? fetchedAtMs,
    int? staleAfterSec,
    double? campusCardBalance,
    double? campusCardBalanceNum,
    bool clearCampusCardBalance = false,
    int? campusCardUpdatedAtMs,
    bool clearCampusCardUpdatedAtMs = false,
    double? electricityRemain,
    double? electricityRemainNum,
    bool clearElectricityRemain = false,
    bool? electricityLow,
    int? electricityUpdatedAtMs,
    bool clearElectricityUpdatedAtMs = false,
    ThudoWidgetLibraryBooking? libraryBooking,
    bool clearLibraryBooking = false,
    int? thosPendingCount,
    bool clearThosPendingCount = false,
    int? thosUpdatedAtMs,
    bool clearThosUpdatedAtMs = false,
  }) {
    final nextCardBalance = clearCampusCardBalance
        ? null
        : (campusCardBalance ?? this.campusCardBalance);
    final nextCardBalanceNum = clearCampusCardBalance
        ? null
        : (campusCardBalanceNum ??
              (campusCardBalance ?? this.campusCardBalanceNum));
    final nextElecRemain = clearElectricityRemain
        ? null
        : (electricityRemain ?? this.electricityRemain);
    final nextElecRemainNum = clearElectricityRemain
        ? null
        : (electricityRemainNum ??
              (electricityRemain ?? this.electricityRemainNum));
    return ThudoWidgetCampusStatusSection(
      fetchedAtMs: fetchedAtMs ?? this.fetchedAtMs,
      staleAfterSec: staleAfterSec ?? this.staleAfterSec,
      campusCardBalance: nextCardBalance,
      campusCardBalanceNum: nextCardBalanceNum,
      campusCardUpdatedAtMs: clearCampusCardUpdatedAtMs
          ? null
          : (campusCardUpdatedAtMs ?? this.campusCardUpdatedAtMs),
      electricityRemain: nextElecRemain,
      electricityRemainNum: nextElecRemainNum,
      electricityLow: electricityLow ?? this.electricityLow,
      electricityUpdatedAtMs: clearElectricityUpdatedAtMs
          ? null
          : (electricityUpdatedAtMs ?? this.electricityUpdatedAtMs),
      libraryBooking: clearLibraryBooking
          ? null
          : (libraryBooking ?? this.libraryBooking),
      thosPendingCount: clearThosPendingCount
          ? null
          : (thosPendingCount ?? this.thosPendingCount),
      thosUpdatedAtMs: clearThosUpdatedAtMs
          ? null
          : (thosUpdatedAtMs ?? this.thosUpdatedAtMs),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ThudoWidgetCampusStatusSection &&
          other.fetchedAtMs == fetchedAtMs &&
          other.staleAfterSec == staleAfterSec &&
          other.campusCardBalance == campusCardBalance &&
          other.campusCardBalanceNum == campusCardBalanceNum &&
          other.campusCardUpdatedAtMs == campusCardUpdatedAtMs &&
          other.electricityRemain == electricityRemain &&
          other.electricityRemainNum == electricityRemainNum &&
          other.electricityLow == electricityLow &&
          other.electricityUpdatedAtMs == electricityUpdatedAtMs &&
          other.libraryBooking == libraryBooking &&
          other.thosPendingCount == thosPendingCount &&
          other.thosUpdatedAtMs == thosUpdatedAtMs;

  @override
  int get hashCode => Object.hash(
    fetchedAtMs,
    staleAfterSec,
    campusCardBalance,
    campusCardBalanceNum,
    campusCardUpdatedAtMs,
    electricityRemain,
    electricityRemainNum,
    electricityLow,
    electricityUpdatedAtMs,
    libraryBooking,
    thosPendingCount,
    thosUpdatedAtMs,
  );
}

@immutable
class ThudoWidgetLaundrySection {
  const ThudoWidgetLaundrySection({
    this.fetchedAtMs = 0,
    this.staleAfterSec = kThudoLaundryStaleAfterSec,
    this.source = ThudoWidgetDataSource.unavailable,
    this.buildingName = '',
    this.freeWashers = 0,
    this.totalWashers = 0,
    this.freeDryers = 0,
    this.totalDryers = 0,
    this.soonestFreeMinutes,
  });

  final int fetchedAtMs;
  final int staleAfterSec;
  final ThudoWidgetDataSource source;
  final String buildingName;
  final int freeWashers;
  final int totalWashers;
  final int freeDryers;
  final int totalDryers;
  final int? soonestFreeMinutes;

  bool isStaleAt(DateTime now) => isStale(fetchedAtMs, staleAfterSec, now);

  Map<String, Object?> toJson() => {
    'fetchedAtMs': fetchedAtMs,
    'staleAfterSec': staleAfterSec,
    'source': source.wireValue,
    'buildingName': buildingName,
    'freeWashers': freeWashers,
    'totalWashers': totalWashers,
    'freeDryers': freeDryers,
    'totalDryers': totalDryers,
    'soonestFreeMinutes': soonestFreeMinutes,
  };

  factory ThudoWidgetLaundrySection.fromJson(Map<String, dynamic> json) {
    return ThudoWidgetLaundrySection(
      fetchedAtMs: _asInt(json['fetchedAtMs']),
      staleAfterSec: _asInt(
        json['staleAfterSec'],
        fallback: kThudoLaundryStaleAfterSec,
      ),
      source: ThudoWidgetDataSource.fromWire(json['source'] as String?),
      buildingName: _asString(json['buildingName']),
      freeWashers: _asInt(json['freeWashers']),
      totalWashers: _asInt(json['totalWashers']),
      freeDryers: _asInt(json['freeDryers']),
      totalDryers: _asInt(json['totalDryers']),
      soonestFreeMinutes: _asNullableInt(json['soonestFreeMinutes']),
    );
  }

  ThudoWidgetLaundrySection copyWith({
    int? fetchedAtMs,
    int? staleAfterSec,
    ThudoWidgetDataSource? source,
    String? buildingName,
    int? freeWashers,
    int? totalWashers,
    int? freeDryers,
    int? totalDryers,
    int? soonestFreeMinutes,
    bool clearSoonestFreeMinutes = false,
  }) {
    return ThudoWidgetLaundrySection(
      fetchedAtMs: fetchedAtMs ?? this.fetchedAtMs,
      staleAfterSec: staleAfterSec ?? this.staleAfterSec,
      source: source ?? this.source,
      buildingName: buildingName ?? this.buildingName,
      freeWashers: freeWashers ?? this.freeWashers,
      totalWashers: totalWashers ?? this.totalWashers,
      freeDryers: freeDryers ?? this.freeDryers,
      totalDryers: totalDryers ?? this.totalDryers,
      soonestFreeMinutes: clearSoonestFreeMinutes
          ? null
          : (soonestFreeMinutes ?? this.soonestFreeMinutes),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ThudoWidgetLaundrySection &&
          other.fetchedAtMs == fetchedAtMs &&
          other.staleAfterSec == staleAfterSec &&
          other.source == source &&
          other.buildingName == buildingName &&
          other.freeWashers == freeWashers &&
          other.totalWashers == totalWashers &&
          other.freeDryers == freeDryers &&
          other.totalDryers == totalDryers &&
          other.soonestFreeMinutes == soonestFreeMinutes;

  @override
  int get hashCode => Object.hash(
    fetchedAtMs,
    staleAfterSec,
    source,
    buildingName,
    freeWashers,
    totalWashers,
    freeDryers,
    totalDryers,
    soonestFreeMinutes,
  );
}

@immutable
class ThudoWidgetTunetSection {
  const ThudoWidgetTunetSection({
    this.fetchedAtMs = 0,
    this.staleAfterSec = kThudoTunetStaleAfterSec,
    this.source = ThudoWidgetDataSource.unavailable,
    this.usedGb,
    this.freeQuotaGb,
    this.balanceYuan,
    this.onlineDevices,
  });

  final int fetchedAtMs;
  final int staleAfterSec;
  final ThudoWidgetDataSource source;
  final double? usedGb;
  final double? freeQuotaGb;
  final double? balanceYuan;
  final int? onlineDevices;

  bool isStaleAt(DateTime now) => isStale(fetchedAtMs, staleAfterSec, now);

  Map<String, Object?> toJson() => {
    'fetchedAtMs': fetchedAtMs,
    'staleAfterSec': staleAfterSec,
    'source': source.wireValue,
    'usedGb': usedGb,
    'freeQuotaGb': freeQuotaGb,
    'balanceYuan': balanceYuan,
    'onlineDevices': onlineDevices,
  };

  factory ThudoWidgetTunetSection.fromJson(Map<String, dynamic> json) {
    return ThudoWidgetTunetSection(
      fetchedAtMs: _asInt(json['fetchedAtMs']),
      staleAfterSec: _asInt(
        json['staleAfterSec'],
        fallback: kThudoTunetStaleAfterSec,
      ),
      source: ThudoWidgetDataSource.fromWire(json['source'] as String?),
      usedGb: _asNullableDouble(json['usedGb']),
      freeQuotaGb: _asNullableDouble(json['freeQuotaGb']),
      balanceYuan: _asNullableDouble(json['balanceYuan']),
      onlineDevices: _asNullableInt(json['onlineDevices']),
    );
  }

  ThudoWidgetTunetSection copyWith({
    int? fetchedAtMs,
    int? staleAfterSec,
    ThudoWidgetDataSource? source,
    double? usedGb,
    bool clearUsedGb = false,
    double? freeQuotaGb,
    bool clearFreeQuotaGb = false,
    double? balanceYuan,
    bool clearBalanceYuan = false,
    int? onlineDevices,
    bool clearOnlineDevices = false,
  }) {
    return ThudoWidgetTunetSection(
      fetchedAtMs: fetchedAtMs ?? this.fetchedAtMs,
      staleAfterSec: staleAfterSec ?? this.staleAfterSec,
      source: source ?? this.source,
      usedGb: clearUsedGb ? null : (usedGb ?? this.usedGb),
      freeQuotaGb: clearFreeQuotaGb ? null : (freeQuotaGb ?? this.freeQuotaGb),
      balanceYuan: clearBalanceYuan ? null : (balanceYuan ?? this.balanceYuan),
      onlineDevices: clearOnlineDevices
          ? null
          : (onlineDevices ?? this.onlineDevices),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ThudoWidgetTunetSection &&
          other.fetchedAtMs == fetchedAtMs &&
          other.staleAfterSec == staleAfterSec &&
          other.source == source &&
          other.usedGb == usedGb &&
          other.freeQuotaGb == freeQuotaGb &&
          other.balanceYuan == balanceYuan &&
          other.onlineDevices == onlineDevices;

  @override
  int get hashCode => Object.hash(
    fetchedAtMs,
    staleAfterSec,
    source,
    usedGb,
    freeQuotaGb,
    balanceYuan,
    onlineDevices,
  );
}

@immutable
class ThudoWidgetLearnUpdateItem {
  const ThudoWidgetLearnUpdateItem({
    required this.id,
    required this.courseName,
    required this.title,
    this.kind = 'notice',
    this.publishedAtMs = 0,
  });

  final String id;
  final String courseName;
  final String title;
  final String kind;
  final int publishedAtMs;

  Map<String, Object?> toJson() => {
    'id': id,
    'courseName': courseName,
    'title': title,
    'kind': kind,
    'publishedAtMs': publishedAtMs,
  };

  factory ThudoWidgetLearnUpdateItem.fromJson(Map<String, dynamic> json) {
    return ThudoWidgetLearnUpdateItem(
      id: _asString(json['id']),
      courseName: _asString(json['courseName']),
      title: _asString(json['title']),
      kind: _asString(json['kind'], fallback: 'notice'),
      publishedAtMs: _asInt(json['publishedAtMs']),
    );
  }

  ThudoWidgetLearnUpdateItem copyWith({
    String? id,
    String? courseName,
    String? title,
    String? kind,
    int? publishedAtMs,
  }) {
    return ThudoWidgetLearnUpdateItem(
      id: id ?? this.id,
      courseName: courseName ?? this.courseName,
      title: title ?? this.title,
      kind: kind ?? this.kind,
      publishedAtMs: publishedAtMs ?? this.publishedAtMs,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ThudoWidgetLearnUpdateItem &&
          other.id == id &&
          other.courseName == courseName &&
          other.title == title &&
          other.kind == kind &&
          other.publishedAtMs == publishedAtMs;

  @override
  int get hashCode => Object.hash(id, courseName, title, kind, publishedAtMs);
}

@immutable
class ThudoWidgetLearnUpdatesSection {
  const ThudoWidgetLearnUpdatesSection({
    this.fetchedAtMs = 0,
    this.staleAfterSec = kThudoLearnUpdatesStaleAfterSec,
    this.source = ThudoWidgetDataSource.unavailable,
    this.unreadCount = 0,
    this.items = const [],
  });

  final int fetchedAtMs;
  final int staleAfterSec;
  final ThudoWidgetDataSource source;
  final int unreadCount;
  final List<ThudoWidgetLearnUpdateItem> items;

  bool isStaleAt(DateTime now) => isStale(fetchedAtMs, staleAfterSec, now);

  Map<String, Object?> toJson() => {
    'fetchedAtMs': fetchedAtMs,
    'staleAfterSec': staleAfterSec,
    'source': source.wireValue,
    'unreadCount': unreadCount,
    'items': [for (final item in items) item.toJson()],
  };

  factory ThudoWidgetLearnUpdatesSection.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    final items = <ThudoWidgetLearnUpdateItem>[];
    if (rawItems is List) {
      for (final entry in rawItems) {
        if (entry is Map) {
          items.add(
            ThudoWidgetLearnUpdateItem.fromJson(
              Map<String, dynamic>.from(entry),
            ),
          );
        }
      }
    }
    return ThudoWidgetLearnUpdatesSection(
      fetchedAtMs: _asInt(json['fetchedAtMs']),
      staleAfterSec: _asInt(
        json['staleAfterSec'],
        fallback: kThudoLearnUpdatesStaleAfterSec,
      ),
      source: ThudoWidgetDataSource.fromWire(json['source'] as String?),
      unreadCount: _asInt(json['unreadCount']),
      items: List.unmodifiable(items),
    );
  }

  ThudoWidgetLearnUpdatesSection copyWith({
    int? fetchedAtMs,
    int? staleAfterSec,
    ThudoWidgetDataSource? source,
    int? unreadCount,
    List<ThudoWidgetLearnUpdateItem>? items,
  }) {
    return ThudoWidgetLearnUpdatesSection(
      fetchedAtMs: fetchedAtMs ?? this.fetchedAtMs,
      staleAfterSec: staleAfterSec ?? this.staleAfterSec,
      source: source ?? this.source,
      unreadCount: unreadCount ?? this.unreadCount,
      items: items == null ? this.items : List.unmodifiable(items),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ThudoWidgetLearnUpdatesSection &&
          other.fetchedAtMs == fetchedAtMs &&
          other.staleAfterSec == staleAfterSec &&
          other.source == source &&
          other.unreadCount == unreadCount &&
          listEquals(other.items, items);

  @override
  int get hashCode => Object.hash(
    fetchedAtMs,
    staleAfterSec,
    source,
    unreadCount,
    Object.hashAll(items),
  );
}

@immutable
class ThudoWidgetSnapshot {
  const ThudoWidgetSnapshot({
    this.version = kThudoWidgetSnapshotVersion,
    required this.generatedAtMs,
    required this.authState,
    this.accountLabel = '',
    this.semesterLabel = '',
    this.currentWeek,
    this.weekCount,
    this.semesterFirstDayMs,
    this.semesterLastDayMs,
    this.config = const ThudoWidgetConfig(),
    this.schedule = const ThudoWidgetScheduleSection(),
    this.todos = const ThudoWidgetTodosSection(),
    this.campusStatus = const ThudoWidgetCampusStatusSection(),
    this.laundry = const ThudoWidgetLaundrySection(),
    this.tunet = const ThudoWidgetTunetSection(),
    this.learnUpdates = const ThudoWidgetLearnUpdatesSection(),
  });

  factory ThudoWidgetSnapshot.empty({
    DateTime? now,
    ThudoWidgetAuthState authState = ThudoWidgetAuthState.signedOut,
    ThudoWidgetConfig config = const ThudoWidgetConfig(),
  }) {
    return ThudoWidgetSnapshot(
      version: kThudoWidgetSnapshotVersion,
      generatedAtMs: (now ?? DateTime.now()).millisecondsSinceEpoch,
      authState: authState,
      config: config,
    );
  }

  final int version;
  final int generatedAtMs;
  final ThudoWidgetAuthState authState;
  final String accountLabel;
  final String semesterLabel;
  final int? currentWeek;
  final int? weekCount;
  final int? semesterFirstDayMs;
  final int? semesterLastDayMs;
  final ThudoWidgetConfig config;
  final ThudoWidgetScheduleSection schedule;
  final ThudoWidgetTodosSection todos;
  final ThudoWidgetCampusStatusSection campusStatus;
  final ThudoWidgetLaundrySection laundry;
  final ThudoWidgetTunetSection tunet;
  final ThudoWidgetLearnUpdatesSection learnUpdates;

  Map<String, Object?> toJson() => {
    'version': version,
    'generatedAtMs': generatedAtMs,
    'authState': authState.wireValue,
    'accountLabel': accountLabel,
    'semesterLabel': semesterLabel,
    'currentWeek': currentWeek,
    'weekCount': weekCount,
    'semesterFirstDayMs': semesterFirstDayMs,
    'semesterLastDayMs': semesterLastDayMs,
    'config': config.toJson(),
    'schedule': schedule.toJson(),
    'todos': todos.toJson(),
    'campusStatus': campusStatus.toJson(),
    'laundry': laundry.toJson(),
    'tunet': tunet.toJson(),
    'learnUpdates': learnUpdates.toJson(),
  };

  factory ThudoWidgetSnapshot.fromJson(Map<String, dynamic> json) {
    final rawConfig = json['config'];
    final rawSchedule = json['schedule'];
    final rawTodos = json['todos'];
    final rawCampusStatus = json['campusStatus'];
    final rawLaundry = json['laundry'];
    final rawTunet = json['tunet'];
    final rawLearnUpdates = json['learnUpdates'];
    return ThudoWidgetSnapshot(
      version: kThudoWidgetSnapshotVersion,
      generatedAtMs: _asInt(json['generatedAtMs']),
      authState: ThudoWidgetAuthState.fromWire(json['authState'] as String?),
      accountLabel: _asString(json['accountLabel']),
      semesterLabel: _asString(json['semesterLabel']),
      currentWeek: _asNullableInt(json['currentWeek']),
      weekCount: _asNullableInt(json['weekCount']),
      semesterFirstDayMs: _asNullableInt(json['semesterFirstDayMs']),
      semesterLastDayMs: _asNullableInt(json['semesterLastDayMs']),
      config: rawConfig is Map
          ? ThudoWidgetConfig.fromJson(Map<String, dynamic>.from(rawConfig))
          : const ThudoWidgetConfig(),
      schedule: rawSchedule is Map
          ? ThudoWidgetScheduleSection.fromJson(
              Map<String, dynamic>.from(rawSchedule),
            )
          : const ThudoWidgetScheduleSection(),
      todos: rawTodos is Map
          ? ThudoWidgetTodosSection.fromJson(Map<String, dynamic>.from(rawTodos))
          : const ThudoWidgetTodosSection(),
      campusStatus: rawCampusStatus is Map
          ? ThudoWidgetCampusStatusSection.fromJson(
              Map<String, dynamic>.from(rawCampusStatus),
            )
          : const ThudoWidgetCampusStatusSection(),
      laundry: rawLaundry is Map
          ? ThudoWidgetLaundrySection.fromJson(
              Map<String, dynamic>.from(rawLaundry),
            )
          : const ThudoWidgetLaundrySection(),
      tunet: rawTunet is Map
          ? ThudoWidgetTunetSection.fromJson(Map<String, dynamic>.from(rawTunet))
          : const ThudoWidgetTunetSection(),
      learnUpdates: rawLearnUpdates is Map
          ? ThudoWidgetLearnUpdatesSection.fromJson(
              Map<String, dynamic>.from(rawLearnUpdates),
            )
          : const ThudoWidgetLearnUpdatesSection(),
    );
  }

  String encode() => jsonEncode(toJson());

  static ThudoWidgetSnapshot? tryDecode(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final map = Map<String, dynamic>.from(decoded);
      final version = _asNullableInt(map['version']);
      if (version != kThudoWidgetSnapshotVersion) {
        return null;
      }
      return ThudoWidgetSnapshot.fromJson(map);
    } on Object {
      return null;
    }
  }

  /// Returns a signed-out snapshot with all personal account, schedule, todo,
  /// campus status, laundry, tunet, and learn updates scrubbed while preserving
  /// user widget [config] and public school calendar fields so TermProgress
  /// widgets keep working offline.
  ThudoWidgetSnapshot scrubForSignedOut({DateTime? now}) {
    return ThudoWidgetSnapshot.empty(
      now: now,
      authState: ThudoWidgetAuthState.signedOut,
      config: config,
    ).copyWith(
      semesterLabel: semesterLabel,
      currentWeek: currentWeek,
      weekCount: weekCount,
      semesterFirstDayMs: semesterFirstDayMs,
      semesterLastDayMs: semesterLastDayMs,
    );
  }

  /// Returns a snapshot updated with [nextAuthState]. Transitioning to
  /// [ThudoWidgetAuthState.signedOut] always scrubs all personal data while
  /// preserving [config].
  ThudoWidgetSnapshot withAuthState(
    ThudoWidgetAuthState nextAuthState, {
    String? accountLabel,
    DateTime? now,
  }) {
    if (nextAuthState == ThudoWidgetAuthState.signedOut) {
      return scrubForSignedOut(now: now);
    }
    return copyWith(
      generatedAtMs: (now ?? DateTime.now()).millisecondsSinceEpoch,
      authState: nextAuthState,
      accountLabel: accountLabel ?? this.accountLabel,
    );
  }

  ThudoWidgetSnapshot copyWith({
    int? version,
    int? generatedAtMs,
    ThudoWidgetAuthState? authState,
    String? accountLabel,
    String? semesterLabel,
    int? currentWeek,
    bool clearCurrentWeek = false,
    int? weekCount,
    bool clearWeekCount = false,
    int? semesterFirstDayMs,
    bool clearSemesterFirstDayMs = false,
    int? semesterLastDayMs,
    bool clearSemesterLastDayMs = false,
    ThudoWidgetConfig? config,
    ThudoWidgetScheduleSection? schedule,
    ThudoWidgetTodosSection? todos,
    ThudoWidgetCampusStatusSection? campusStatus,
    ThudoWidgetLaundrySection? laundry,
    ThudoWidgetTunetSection? tunet,
    ThudoWidgetLearnUpdatesSection? learnUpdates,
  }) {
    return ThudoWidgetSnapshot(
      version: version ?? this.version,
      generatedAtMs: generatedAtMs ?? this.generatedAtMs,
      authState: authState ?? this.authState,
      accountLabel: accountLabel ?? this.accountLabel,
      semesterLabel: semesterLabel ?? this.semesterLabel,
      currentWeek: clearCurrentWeek ? null : (currentWeek ?? this.currentWeek),
      weekCount: clearWeekCount ? null : (weekCount ?? this.weekCount),
      semesterFirstDayMs: clearSemesterFirstDayMs
          ? null
          : (semesterFirstDayMs ?? this.semesterFirstDayMs),
      semesterLastDayMs: clearSemesterLastDayMs
          ? null
          : (semesterLastDayMs ?? this.semesterLastDayMs),
      config: config ?? this.config,
      schedule: schedule ?? this.schedule,
      todos: todos ?? this.todos,
      campusStatus: campusStatus ?? this.campusStatus,
      laundry: laundry ?? this.laundry,
      tunet: tunet ?? this.tunet,
      learnUpdates: learnUpdates ?? this.learnUpdates,
    );
  }

  /// Computes deduplicated future [DateTime] milestones over the next 24 hours
  /// for Android `AlarmManager` / timeline scheduling:
  /// - Campus midnight rollover (`00:00:05` UTC+8)
  /// - Every course/exam start & end within `(now, now + 24h]`
  /// - Upcoming incomplete DDL deadlines and their `config.ddlUrgentHours`
  ///   warning crossings
  /// - Library booking start, end, and check-in deadline
  /// - Laundry 15-minute TTL expiry (`laundry.fetchedAtMs + staleAfterSec*1000`)
  /// - Periodic 30-min (first 4h) / 1-hour (4h..24h) fallback ticks
  ///
  /// High-priority domain milestones are preserved first; periodic fallback
  /// ticks fill remaining slots up to [maxEntries] (default 24).
  List<DateTime> computeScheduledUpdateTimes(
    DateTime now, {
    int maxEntries = 24,
  }) {
    if (maxEntries <= 0 || authState == ThudoWidgetAuthState.signedOut) {
      return const [];
    }
    final nowUtc = now.toUtc();
    final nowMs = nowUtc.millisecondsSinceEpoch;
    final windowEndMs = nowUtc
        .add(const Duration(hours: 24))
        .millisecondsSinceEpoch;

    final domainMilestonesMs = <int>[];
    void addMilestone(int? epochMs) {
      if (epochMs == null) return;
      if (epochMs > nowMs && epochMs <= windowEndMs) {
        domainMilestonesMs.add(epochMs);
      }
    }

    // 1. Next campus midnight rollover (00:00:05 UTC+8).
    final wallNow = campusWallTime(nowUtc);
    final nextCampusMidnightRolloverUtc = DateTime.utc(
      wallNow.year,
      wallNow.month,
      wallNow.day + 1,
      0,
      0,
      5,
    ).subtract(const Duration(hours: 8));
    addMilestone(nextCampusMidnightRolloverUtc.millisecondsSinceEpoch);

    // 2. Course / exam schedule event start & end times.
    for (final event in schedule.events) {
      addMilestone(event.startsAtMs);
      addMilestone(event.endsAtMs);
    }

    // 3. Incomplete DDL deadlines and configurable urgent warning crossings.
    final urgentLeadMs = config.ddlUrgentHours * 60 * 60 * 1000;
    for (final todo in todos.items) {
      if (todo.isCompleted || !todo.hasDeadline) continue;
      addMilestone(todo.dueAtMs);
      if (urgentLeadMs > 0) {
        addMilestone(todo.dueAtMs - urgentLeadMs);
      }
    }

    // 4. Library booking start, end, and check-in deadline.
    final booking = campusStatus.libraryBooking;
    if (booking != null) {
      addMilestone(booking.startsAtMs);
      addMilestone(booking.endsAtMs);
      addMilestone(booking.checkInDeadlineMs);
    }

    // 5. Laundry TTL expiry (15-min default) so widgets flip to stale on time.
    if (laundry.fetchedAtMs > 0 && laundry.staleAfterSec > 0) {
      addMilestone(laundry.fetchedAtMs + laundry.staleAfterSec * 1000);
    }

    // Deduplicate domain milestones (collapsing entries within 30 seconds).
    final selectedMs = _dedupeSorted(domainMilestonesMs, minGapMs: 30 * 1000);
    if (selectedMs.length >= maxEntries) {
      return [
        for (final ms in selectedMs.take(maxEntries))
          DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true),
      ];
    }

    // 6. Periodic fallback ticks: 30-min for first 4h, then 1-hour up to 24h.
    final fallbackTicksMs = <int>[];
    var cursorMs = nowMs;
    const thirtyMinMs = 30 * 60 * 1000;
    const oneHourMs = 60 * 60 * 1000;
    final fourHoursEndMs = nowMs + 4 * oneHourMs;
    while (true) {
      final stepMs = cursorMs < fourHoursEndMs ? thirtyMinMs : oneHourMs;
      cursorMs += stepMs;
      if (cursorMs > windowEndMs) break;
      fallbackTicksMs.add(cursorMs);
    }

    // Add fallback ticks that aren't within 5 minutes of an existing milestone.
    const fallbackMinGapMs = 5 * 60 * 1000;
    for (final tickMs in fallbackTicksMs) {
      if (selectedMs.length >= maxEntries) break;
      final tooClose = selectedMs.any(
        (existing) => (existing - tickMs).abs() < fallbackMinGapMs,
      );
      if (!tooClose) {
        selectedMs.add(tickMs);
      }
    }

    selectedMs.sort();
    return [
      for (final ms in selectedMs.take(maxEntries))
        DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true),
    ];
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ThudoWidgetSnapshot &&
          other.version == version &&
          other.generatedAtMs == generatedAtMs &&
          other.authState == authState &&
          other.accountLabel == accountLabel &&
          other.semesterLabel == semesterLabel &&
          other.currentWeek == currentWeek &&
          other.weekCount == weekCount &&
          other.semesterFirstDayMs == semesterFirstDayMs &&
          other.semesterLastDayMs == semesterLastDayMs &&
          other.config == config &&
          other.schedule == schedule &&
          other.todos == todos &&
          other.campusStatus == campusStatus &&
          other.laundry == laundry &&
          other.tunet == tunet &&
          other.learnUpdates == learnUpdates;

  @override
  int get hashCode => Object.hash(
    version,
    generatedAtMs,
    authState,
    accountLabel,
    semesterLabel,
    currentWeek,
    weekCount,
    semesterFirstDayMs,
    semesterLastDayMs,
    config,
    schedule,
    todos,
    campusStatus,
    laundry,
    tunet,
    learnUpdates,
  );
}

List<String> _normalizeStringList(
  Object? raw, {
  required List<String> allowed,
  required List<String> fallback,
  required int minLength,
  required int maxLength,
}) {
  if (raw is! List) return fallback;
  final seen = <String>{};
  final result = <String>[];
  for (final item in raw) {
    if (item is String && allowed.contains(item) && seen.add(item)) {
      result.add(item);
      if (result.length >= maxLength) break;
    }
  }
  if (result.length < minLength) return fallback;
  return result;
}

List<int> _dedupeSorted(List<int> raw, {required int minGapMs}) {
  if (raw.isEmpty) return <int>[];
  final sorted = List<int>.of(raw)..sort();
  final result = <int>[sorted.first];
  for (var i = 1; i < sorted.length; i++) {
    if (sorted[i] - result.last >= minGapMs) {
      result.add(sorted[i]);
    }
  }
  return result;
}

String _asString(Object? value, {String fallback = ''}) {
  if (value is String) return value;
  return fallback;
}

int _asInt(Object? value, {int fallback = 0}) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? fallback;
  return fallback;
}

int? _asNullableInt(Object? value) {
  if (value == null) return null;
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value);
  return null;
}

double? _asNullableDouble(Object? value) {
  if (value == null) return null;
  if (value is double) return value;
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value);
  return null;
}
