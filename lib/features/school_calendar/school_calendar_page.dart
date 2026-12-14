import 'dart:async';

import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import 'package:thudo/core/core.dart' hide ThudoSurface, ThudoSurfaceTone;

import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/data/runtime_lifecycle.dart';
import 'package:thudo/features/overview/widgets/overview_components.dart'
    hide ThudoStatusPill;
import 'package:thudo/features/services/widgets/service_action_views.dart';
import 'package:thudo/features/services/widgets/service_feature_frame.dart';
import 'package:thudo/state/service_action_state.dart';

/// Presents the official school calendar image for the selected year,
/// semester, and language.
class SchoolCalendarPage extends StatefulWidget {
  const SchoolCalendarPage({
    super.key,
    required this.gateway,
    this.onSessionExpired,
    this.onRequestError,
  });

  final SchoolCalendarRuntimeGateway gateway;
  final VoidCallback? onSessionExpired;
  final void Function(Object error)? onRequestError;

  @override
  State<SchoolCalendarPage> createState() => _SchoolCalendarPageState();
}

class _SchoolCalendarPageState extends State<SchoolCalendarPage>
    with SingleTickerProviderStateMixin {
  final _scope = RuntimeReadScope(
    priority: RuntimeOperationPriority.foreground,
  );
  final TransformationController _transformController =
      TransformationController();
  late final AnimationController _zoomController;
  Animation<Matrix4>? _zoomAnimation;
  Offset? _doubleTapLocalPosition;
  int? _year;
  int? _latestYear;
  String _semester = 'autumn';
  String _language = 'zh';
  SchoolCalendar? _image;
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
  }

  @override
  void dispose() {
    _generation++;
    _zoomController.dispose();
    _transformController.dispose();
    _scope.dispose();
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
      final image = validateSchoolCalendar(
        await _scope.run(
          () => widget.gateway.loadSchoolCalendar(
            year: _year,
            semester: _semester,
            language: _language,
          ),
        ),
      );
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
          onPressed: _loading ? null : () => unawaited(_load()),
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
                                      _image!.imageBytes,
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
