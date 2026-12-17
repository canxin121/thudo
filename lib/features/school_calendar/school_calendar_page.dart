import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thukit/info_portal.dart';
import 'package:thukit/registrar_calendar.dart' as calendar_sdk;

import 'package:thudo/core/core.dart' hide ThudoSurface, ThudoSurfaceTone;

import 'package:thudo/features/overview/widgets/overview_components.dart'
    hide ThudoStatusPill;
import 'package:thudo/features/services/widgets/service_action_views.dart';
import 'package:thudo/features/services/widgets/service_feature_frame.dart';
import 'package:thudo/state/service_action_state.dart';
import 'package:thudo/state/thukit_client_provider.dart';
import 'package:thudo/state/thukit_registrar_controller.dart';

/// Presents the official school calendar image for the selected year,
/// semester, and language.
class SchoolCalendarPage extends ConsumerStatefulWidget {
  const SchoolCalendarPage({
    super.key,
    this.gateway,
    this.onSessionExpired,
    this.onRequestError,
    this.officialCalendarLoader,
  });

  /// Deprecated: retained only for call-site compatibility until Wave 3.
  final Object? gateway;
  final VoidCallback? onSessionExpired;
  final void Function(Object error)? onRequestError;

  /// Optional loader override for [InfoPortalClient.officialInfoSchoolCalendar].
  final Future<OfficialSchoolCalendarInfo> Function()? officialCalendarLoader;

  @override
  ConsumerState<SchoolCalendarPage> createState() => _SchoolCalendarPageState();
}

class _SchoolCalendarPageState extends ConsumerState<SchoolCalendarPage>
    with SingleTickerProviderStateMixin {
  final TransformationController _transformController =
      TransformationController();
  late final AnimationController _zoomController;
  Animation<Matrix4>? _zoomAnimation;
  Offset? _doubleTapLocalPosition;
  int? _year;
  int? _latestYear;
  String _semester = 'autumn';
  String _language = 'zh';
  calendar_sdk.SchoolCalendarImage? _image;
  OfficialSchoolCalendarInfo? _officialCalendar;
  bool _officialExpanded = false;
  Object? _error;
  bool _loading = true;
  bool _switchingSelection = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _zoomController = AnimationController(vsync: this)
      ..addListener(() {
        final anim = _zoomAnimation;
        if (anim != null) {
          _transformController.value = anim.value;
        }
      });
    Future<void>.microtask(_load);
    Future<void>.microtask(_loadOfficialCalendar);
  }

  Future<void> _loadOfficialCalendar() async {
    try {
      final OfficialSchoolCalendarInfo info;
      final customLoader = widget.officialCalendarLoader;
      if (customLoader != null) {
        info = await customLoader();
      } else {
        if (!mounted) return;
        final client = await ref.read(thuKitClientProvider.future);
        info = await client.infoPortal.officialInfoSchoolCalendar();
      }
      if (!mounted) return;
      final hasContent =
          info.title.trim().isNotEmpty ||
          info.calendarImageUrls.isNotEmpty ||
          (info.englishCalendarUrl?.trim().isNotEmpty ?? false) ||
          info.holidayNotices.isNotEmpty ||
          info.adjustmentDiagramUrls.isNotEmpty;
      if (!hasContent) return;
      setState(() {
        _officialCalendar = info;
      });
    } on Object {
      // Silently ignore failures so the existing school calendar view is unaffected.
    }
  }

  @override
  void dispose() {
    _generation++;
    _zoomController.dispose();
    _transformController.dispose();
    super.dispose();
  }

  void _animateZoomTo(Matrix4 target) {
    final duration = ThudoMotion.durationOf(context, ThudoMotion.medium);
    _zoomController.stop();
    if (duration == Duration.zero) {
      _transformController.value = target;
      return;
    }
    _zoomController.duration = duration;
    _zoomAnimation = Matrix4Tween(
      begin: _transformController.value.clone(),
      end: target,
    ).animate(
      CurvedAnimation(
        parent: _zoomController,
        curve: ThudoMotion.standard,
      ),
    );
    _zoomController.forward(from: 0);
  }

  void _resetZoom() {
    _animateZoomTo(Matrix4.identity());
  }

  void _handleDoubleTap() {
    final currentScale = _transformController.value.getMaxScaleOnAxis();
    if (currentScale > 1.05) {
      _animateZoomTo(Matrix4.identity());
      return;
    }
    const targetScale = 2.5;
    final tapPos = _doubleTapLocalPosition;
    final target = Matrix4.identity()
      ..setEntry(0, 0, targetScale)
      ..setEntry(1, 1, targetScale);
    if (tapPos != null) {
      target
        ..setEntry(0, 3, -tapPos.dx * (targetScale - 1))
        ..setEntry(1, 3, -tapPos.dy * (targetScale - 1));
    }
    _animateZoomTo(target);
  }

  Future<void> _load({bool switchingSelection = false}) async {
    if (!mounted || (_loading && _generation != 0)) return;
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _switchingSelection = switchingSelection;
      _error = null;
    });
    try {
      final read = await ref.read(thuKitRegistrarReadProvider.future);
      final result = await read.schoolCalendarImage(
        year: _year,
        semester: _semester == 'spring'
            ? calendar_sdk.SchoolCalendarSemester.spring
            : calendar_sdk.SchoolCalendarSemester.autumn,
        language: _language == 'en'
            ? calendar_sdk.SchoolCalendarLanguage.english
            : calendar_sdk.SchoolCalendarLanguage.chinese,
      );
      final image = result.data;
      if (image.bytes.isEmpty) {
        throw StateError('学校校历图片为空，请稍后重试');
      }
      if (!mounted || generation != _generation) return;
      if (switchingSelection || _image == null) {
        _resetZoom();
      }
      setState(() {
        _image = image;
        _latestYear = image.latestYear;
        _year = image.year;
        _loading = false;
        _switchingSelection = false;
      });
    } on Object catch (error) {
      if (!mounted || generation != _generation) return;
      widget.onRequestError?.call(error);
      setState(() {
        _error = error;
        _loading = false;
        _switchingSelection = false;
      });
    }
  }

  void _choose({int? year, String? semester, String? language}) {
    if (_loading) return;
    setState(() {
      if (year != null) _year = year;
      if (semester != null) _semester = semester;
      if (language != null) _language = language;
    });
    unawaited(_load(switchingSelection: true));
  }

  List<int> _availableYears() {
    final maxYear = _latestYear ?? _year ?? DateTime.now().year;
    final minYear = maxYear < 2000 ? maxYear : 2000;
    final years = <int>[
      for (var y = maxYear; y >= minYear; y--) y,
    ];
    if (_year != null && !years.contains(_year)) {
      years.add(_year!);
      years.sort((a, b) => b.compareTo(a));
    }
    return years;
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    final sessionProblem =
        error != null && isServiceSessionProblem(error.toString());
    final screen = MediaQuery.sizeOf(context);
    final contentWidth = (screen.width * 0.92).clamp(320.0, 1080.0);
    final contentHeight = (screen.height * 0.86).clamp(400.0, 780.0);
    final years = _availableYears();
    final selectedYear = _year ?? years.first;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final filterControls = ThudoEqualRow(
      spacing: 10,
      runSpacing: 6,
      minItemWidth: 110,
      maxColumns: 3,
      children: [
        Row(
          children: [
            Text(
              '年份',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: DropdownButton<int>(
                key: const ValueKey<String>(
                  'school-calendar-year-dropdown',
                ),
                isExpanded: true,
                isDense: true,
                underline: const SizedBox.shrink(),
                value: selectedYear,
                items: [
                  for (final year in years)
                    DropdownMenuItem<int>(
                      value: year,
                      child: Text(
                        '$year 学年',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                ],
                onChanged: _loading
                    ? null
                    : (value) {
                        if (value != null && value != _year) {
                          _choose(year: value);
                        }
                      },
              ),
            ),
          ],
        ),
        DropdownButton<String>(
          isExpanded: true,
          isDense: true,
          underline: const SizedBox.shrink(),
          value: _semester,
          items: const [
            DropdownMenuItem(value: 'autumn', child: Text('秋季')),
            DropdownMenuItem(value: 'spring', child: Text('春季')),
          ],
          onChanged: _loading
              ? null
              : (value) {
                  if (value != null && value != _semester) {
                    _choose(semester: value);
                  }
                },
        ),
        DropdownButton<String>(
          isExpanded: true,
          isDense: true,
          underline: const SizedBox.shrink(),
          value: _language,
          items: const [
            DropdownMenuItem(value: 'zh', child: Text('中文')),
            DropdownMenuItem(value: 'en', child: Text('English')),
          ],
          onChanged: _loading
              ? null
              : (value) {
                  if (value != null && value != _language) {
                    _choose(language: value);
                  }
                },
        ),
      ],
    );

    final zoomHint = Text(
      '支持双击、双指或滚轮放大查看日期细节，拖动可自由平移。',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.bodySmall?.copyWith(
        color: scheme.onSurfaceVariant,
      ),
    );

    return ServiceFeatureFrame(
      title: const Text('学校校历'),
      actions: [
        if (_image != null && error == null)
          _foruiButton(
            context,
            key: const ValueKey<String>('school-calendar-reset-zoom'),
            variant: FButtonVariant.outline,
            size: FButtonSizeVariant.sm,
            onPress: _resetZoom,
            prefix: const Icon(Icons.center_focus_strong_outlined, size: 16),
            child: const Text('重置缩放'),
          ),
        ThudoIconButton(
          tooltip: '刷新校历',
          onPressed: _loading
              ? null
              : () {
                  unawaited(_load());
                  unawaited(_loadOfficialCalendar());
                },
          icon: _loading && _image != null
              ? const ThudoActivityIndicator(size: 18)
              : const Icon(Icons.refresh),
        ),
        if (sessionProblem && widget.onSessionExpired != null)
          _foruiButton(
            context,
            variant: FButtonVariant.ghost,
            size: FButtonSizeVariant.sm,
            onPress: () =>
                recoverServiceSession(context, widget.onSessionExpired!),
            child: const Text('继续登录'),
          ),
        ServiceCloseButton(enabled: !_loading),
      ],
      content: SizedBox(
        width: contentWidth,
        height: contentHeight,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _SemesterSummaryCard(
              year: selectedYear,
              semester: _semester,
            ),
            const SizedBox(height: 6),
            ThudoSurface(
              tone: ThudoSurfaceTone.subtle,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  filterControls,
                  const SizedBox(height: 4),
                  zoomHint,
                ],
              ),
            ),
            if (_officialCalendar != null) ...[
              const SizedBox(height: 6),
              _OfficialInfoCalendarPanel(
                info: _officialCalendar!,
                expanded: _officialExpanded,
                onToggleExpanded: () =>
                    setState(() => _officialExpanded = !_officialExpanded),
              ),
            ],
            const SizedBox(height: 6),
            ThudoFixedProgressSlot(active: _loading && _image != null),
            Expanded(
              child: ThudoAnimatedSwitcher(
                duration: ThudoMotion.normal,
                child: _loading && _image == null
                    ? const KeyedSubtree(
                        key: ValueKey<String>('school-calendar-loading'),
                        child: ThudoCalendarImageSkeleton(),
                      )
                    : error != null
                    ? KeyedSubtree(
                        key: const ValueKey<String>('school-calendar-error'),
                        child: ServiceActionErrorView(
                          message: error.toString(),
                          sessionExpired: sessionProblem,
                          onRetry: _load,
                        ),
                      )
                    : KeyedSubtree(
                        key: const ValueKey<String>('school-calendar-ready'),
                        child: ThudoStaleOverlay(
                          stale: _loading && _switchingSelection,
                          staleOpacity: 0.9,
                          child: ThudoSurface(
                            tone: ThudoSurfaceTone.subtle,
                            child: ClipRRect(
                              borderRadius: ThudoRadius.medium,
                              child: GestureDetector(
                                onDoubleTapDown: (details) =>
                                    _doubleTapLocalPosition =
                                        details.localPosition,
                                onDoubleTap: _handleDoubleTap,
                                child: InteractiveViewer(
                                  transformationController:
                                      _transformController,
                                  onInteractionStart: (_) =>
                                      _zoomController.stop(),
                                  minScale: 0.5,
                                  maxScale: 5,
                                  boundaryMargin: const EdgeInsets.all(80),
                                  child: Center(
                                    child: Image.memory(
                                      _image!.bytes,
                                      fit: BoxFit.contain,
                                      gaplessPlayback: true,
                                      frameBuilder: thudoImageFrameBuilder(),
                                      errorBuilder: (_, _, _) =>
                                          ServiceActionErrorView(
                                            message: '学校校历图片无法解码，请重试',
                                            onRetry: _load,
                                          ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CalendarMilestone {
  const _CalendarMilestone({
    required this.monthLabel,
    required this.dayText,
    required this.title,
    required this.subtitle,
    required this.tone,
  });

  final String monthLabel;
  final String dayText;
  final String title;
  final String subtitle;
  final ThudoStatusTone tone;
}

class _SemesterSummaryCard extends StatelessWidget {
  const _SemesterSummaryCard({
    required this.year,
    required this.semester,
  });

  final int year;
  final String semester;

  static const int _totalWeeks = 18;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);

    final isAutumn = semester == 'autumn';
    final start = isAutumn ? DateTime(year, 9, 14) : DateTime(year + 1, 2, 22);
    final end = start.add(const Duration(days: _totalWeeks * 7 - 1));
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    final totalDays = end.difference(start).inDays.clamp(1, 10000);
    final double progress;
    final String weekLabel;
    final String statusLabel;
    final ThudoStatusTone statusTone;
    final Color accentColor;

    if (today.isBefore(start)) {
      progress = 0.0;
      weekLabel = '共 $_totalWeeks 教学周';
      statusLabel = '尚未开课';
      statusTone = ThudoStatusTone.info;
      accentColor = tokens.info;
    } else if (today.isAfter(end)) {
      progress = 1.0;
      weekLabel = '第 $_totalWeeks / $_totalWeeks 周';
      statusLabel = '已结课';
      statusTone = ThudoStatusTone.success;
      accentColor = tokens.success;
    } else {
      final elapsed = today.difference(start).inDays;
      final remaining = end.difference(today).inDays;
      final currentWeek = ((elapsed ~/ 7) + 1).clamp(1, _totalWeeks);
      progress = (elapsed / totalDays).clamp(0.0, 1.0);
      weekLabel = '第 $currentWeek / $_totalWeeks 周';
      statusLabel = '剩余 $remaining 天';
      statusTone = ThudoStatusTone.primary;
      accentColor = scheme.primary;
    }

    final percent = (progress * 100).round();
    final termTitle = isAutumn
        ? '$year-${year + 1} 秋季学期'
        : '$year-${year + 1} 春季学期';

    final milestones = isAutumn
        ? const <_CalendarMilestone>[
            _CalendarMilestone(
              monthLabel: '9月',
              dayText: '14',
              title: '开学',
              subtitle: '第 1 周',
              tone: ThudoStatusTone.info,
            ),
            _CalendarMilestone(
              monthLabel: '10月',
              dayText: '1',
              title: '国庆节',
              subtitle: '法定假日',
              tone: ThudoStatusTone.warning,
            ),
            _CalendarMilestone(
              monthLabel: '1月',
              dayText: '1',
              title: '元旦',
              subtitle: '法定假日',
              tone: ThudoStatusTone.warning,
            ),
            _CalendarMilestone(
              monthLabel: '1月',
              dayText: '11',
              title: '期末周',
              subtitle: '考试周',
              tone: ThudoStatusTone.danger,
            ),
          ]
        : const <_CalendarMilestone>[
            _CalendarMilestone(
              monthLabel: '2月',
              dayText: '22',
              title: '开学',
              subtitle: '第 1 周',
              tone: ThudoStatusTone.info,
            ),
            _CalendarMilestone(
              monthLabel: '4月',
              dayText: '5',
              title: '清明节',
              subtitle: '法定假日',
              tone: ThudoStatusTone.warning,
            ),
            _CalendarMilestone(
              monthLabel: '5月',
              dayText: '1',
              title: '劳动节',
              subtitle: '法定假日',
              tone: ThudoStatusTone.warning,
            ),
            _CalendarMilestone(
              monthLabel: '6月',
              dayText: '21',
              title: '期末周',
              subtitle: '考试周',
              tone: ThudoStatusTone.danger,
            ),
          ];

    final progressSummary = Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        ThudoProgressRing(
          value: progress,
          size: 38,
          strokeWidth: 4,
          activeColor: accentColor,
          centerText: '$percent%',
        ),
        const SizedBox(width: 10),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                termTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ThudoStatusPill(
                    label: weekLabel,
                    icon: Icons.calendar_today_outlined,
                    tone: statusTone,
                    compact: true,
                  ),
                  ThudoStatusPill(
                    label: statusLabel,
                    tone: ThudoStatusTone.neutral,
                    compact: true,
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );

    final milestoneStrip = ThudoEqualRow(
      spacing: 6,
      runSpacing: 6,
      minItemWidth: 120,
      maxColumns: 4,
      children: [
        for (final milestone in milestones)
          _CalendarMilestoneChip(milestone: milestone),
      ],
    );

    return ThudoSurface(
      key: const ValueKey<String>('school-calendar-summary-card'),
      leadingAccentColor: accentColor,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth >= 680) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 280),
                  child: progressSummary,
                ),
                const SizedBox(width: 12),
                Expanded(child: milestoneStrip),
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              progressSummary,
              const SizedBox(height: 6),
              milestoneStrip,
            ],
          );
        },
      ),
    );
  }
}

class _CalendarMilestoneChip extends StatelessWidget {
  const _CalendarMilestoneChip({required this.milestone});

  final _CalendarMilestone milestone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final accent = switch (milestone.tone) {
      ThudoStatusTone.primary => scheme.primary,
      ThudoStatusTone.success => tokens.success,
      ThudoStatusTone.warning => tokens.warning,
      ThudoStatusTone.danger => tokens.danger,
      ThudoStatusTone.info => tokens.info,
      ThudoStatusTone.neutral => scheme.onSurfaceVariant,
    };

    return ThudoSurface(
      tone: ThudoSurfaceTone.subtle,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ThudoTearOffDateBadge(
            topLabel: milestone.monthLabel,
            dayText: milestone.dayText,
            accentColor: accent,
            width: 34,
            compact: true,
          ),
          const SizedBox(width: 6),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                milestone.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                milestone.subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _OfficialInfoCalendarPanel extends StatelessWidget {
  const _OfficialInfoCalendarPanel({
    required this.info,
    required this.expanded,
    required this.onToggleExpanded,
  });

  final OfficialSchoolCalendarInfo info;
  final bool expanded;
  final VoidCallback onToggleExpanded;

  Future<void> _openWebView(
    BuildContext context, {
    required String title,
    required String url,
    String? subtitle,
  }) async {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return;
    await openAuthenticatedWebView(
      context,
      title: title,
      url: trimmed,
      subtitle: subtitle,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final title = info.title.trim().isEmpty ? '官方 INFO 校历' : info.title.trim();
    final englishUrl = info.englishCalendarUrl?.trim() ?? '';
    final metaParts = <String>[
      if (info.department != null && info.department!.trim().isNotEmpty)
        info.department!.trim(),
      if (info.publishedAt != null && info.publishedAt!.trim().isNotEmpty)
        info.publishedAt!.trim(),
    ];
    final hasDetailItems =
        info.holidayNotices.isNotEmpty ||
        info.adjustmentDiagramUrls.isNotEmpty ||
        info.calendarImageUrls.length > 1;

    final actionButtons = <Widget>[
      if (info.calendarImageUrls.isNotEmpty)
        _foruiButton(
          context,
          key: const ValueKey<String>(
            'school-calendar-official-hd-button',
          ),
          variant: FButtonVariant.outline,
          size: FButtonSizeVariant.sm,
          onPress: () => unawaited(
            _openWebView(
              context,
              title: '$title（高清原图）',
              url: info.calendarImageUrls.first,
              subtitle: 'INFO 官方高清校历原图',
            ),
          ),
          prefix: const Icon(Icons.hd_outlined, size: 15),
          child: const Text('高清原图'),
        ),
      if (englishUrl.isNotEmpty)
        _foruiButton(
          context,
          key: const ValueKey<String>(
            'school-calendar-official-en-button',
          ),
          variant: FButtonVariant.outline,
          size: FButtonSizeVariant.sm,
          onPress: () => unawaited(
            _openWebView(
              context,
              title: 'English School Calendar',
              url: englishUrl,
              subtitle: 'INFO 官方英文版校历',
            ),
          ),
          prefix: const Icon(Icons.translate_rounded, size: 15),
          child: const Text('英文版'),
        ),
      if (hasDetailItems)
        _foruiButton(
          context,
          key: const ValueKey<String>(
            'school-calendar-official-toggle',
          ),
          variant: FButtonVariant.ghost,
          size: FButtonSizeVariant.sm,
          onPress: onToggleExpanded,
          prefix: Icon(
            expanded
                ? Icons.expand_less_rounded
                : Icons.expand_more_rounded,
            size: 16,
          ),
          child: Text(
            expanded
                ? '收起'
                : '通知与调课 (${info.holidayNotices.length + info.adjustmentDiagramUrls.length})',
          ),
        ),
    ];

    return ThudoSurface(
      key: const ValueKey<String>('school-calendar-official-info-panel'),
      tone: ThudoSurfaceTone.subtle,
      leadingAccentColor: tokens.info,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const ThudoStatusPill(
                icon: Icons.verified_outlined,
                label: 'INFO 官方权威源',
                tone: ThudoStatusTone.info,
                compact: true,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (metaParts.isNotEmpty)
                      Text(
                        metaParts.join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          if (actionButtons.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: actionButtons,
            ),
          ],
          if (expanded && hasDetailItems) ...[
            const SizedBox(height: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 200),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (info.calendarImageUrls.length > 1) ...[
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (var i = 0; i < info.calendarImageUrls.length; i++)
                            _foruiButton(
                              context,
                              variant: FButtonVariant.outline,
                              size: FButtonSizeVariant.sm,
                              onPress: () => unawaited(
                                _openWebView(
                                  context,
                                  title: '$title（高清原图 ${i + 1}）',
                                  url: info.calendarImageUrls[i],
                                  subtitle: 'INFO 官方高清校历原图',
                                ),
                              ),
                              prefix: const Icon(
                                Icons.image_outlined,
                                size: 14,
                              ),
                              child: Text('校历原图 ${i + 1}'),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                    ],
                    if (info.holidayNotices.isNotEmpty) ...[
                      Text(
                        '节假日放假调课通知',
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 4),
                      for (final notice in info.holidayNotices) ...[
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Row(
                            children: [
                              Expanded(
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(6),
                                  onTap: notice.url.trim().isEmpty
                                      ? null
                                      : () => unawaited(
                                          _openWebView(
                                            context,
                                            title: notice.title.trim().isEmpty
                                                ? '节假日放假调课通知'
                                                : notice.title.trim(),
                                            url: notice.url,
                                            subtitle: 'INFO 节假日调课通知',
                                          ),
                                        ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 4,
                                      horizontal: 4,
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          Icons.campaign_outlined,
                                          size: 14,
                                          color: tokens.warning,
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: Text(
                                            notice.title.trim().isEmpty
                                                ? notice.url.trim()
                                                : notice.title.trim(),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w600,
                                                ),
                                          ),
                                        ),
                                        Icon(
                                          Icons.open_in_new_rounded,
                                          size: 13,
                                          color: scheme.onSurfaceVariant,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              if (notice.diagramUrl != null &&
                                  notice.diagramUrl!.trim().isNotEmpty) ...[
                                const SizedBox(width: 6),
                                _foruiButton(
                                  context,
                                  variant: FButtonVariant.ghost,
                                  size: FButtonSizeVariant.sm,
                                  onPress: () => unawaited(
                                    _openWebView(
                                      context,
                                      title: '${notice.title.trim()}（调课示意图）',
                                      url: notice.diagramUrl!,
                                      subtitle: 'INFO 调课示意图',
                                    ),
                                  ),
                                  prefix: const Icon(
                                    Icons.image_outlined,
                                    size: 13,
                                  ),
                                  child: const Text('示意图'),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ],
                    if (info.adjustmentDiagramUrls.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        '调课示意图',
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (
                            var i = 0;
                            i < info.adjustmentDiagramUrls.length;
                            i++
                          )
                            _foruiButton(
                              context,
                              variant: FButtonVariant.outline,
                              size: FButtonSizeVariant.sm,
                              onPress: () => unawaited(
                                _openWebView(
                                  context,
                                  title: '调课示意图 ${i + 1}',
                                  url: info.adjustmentDiagramUrls[i],
                                  subtitle: 'INFO 官方调课示意图',
                                ),
                              ),
                              prefix: const Icon(
                                Icons.calendar_view_week_outlined,
                                size: 14,
                              ),
                              child: Text('调课示意图 ${i + 1}'),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

Widget _foruiButton(
  BuildContext context, {
  Key? key,
  required FButtonVariant variant,
  FButtonSizeVariant size = FButtonSizeVariant.sm,
  required VoidCallback? onPress,
  Widget? prefix,
  bool expand = false,
  required Widget child,
}) {
  final button = FButton(
    key: key,
    variant: variant,
    size: size,
    mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
    onPress: onPress,
    prefix: prefix,
    child: child,
  );
  if (hasForuiTheme(context)) return button;
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return FTheme(
    data: isDark ? FTheme.neutral.dark.touch : FTheme.neutral.light.touch,
    child: button,
  );
}
