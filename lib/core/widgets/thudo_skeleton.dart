import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../design_system/thudo_motion.dart';
import '../design_system/thudo_radius.dart';
import '../design_system/thudo_spacing.dart';
import '../design_system/thudo_theme_extension.dart';

/// Provides a single shared shimmer phase to all descendant [ThudoSkeletonBox]
/// widgets so an entire page shimmers in unison with O(1) ticker overhead.
class ThudoShimmerScope extends StatefulWidget {
  const ThudoShimmerScope({super.key, required this.child});

  final Widget child;

  static Animation<double>? maybeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<_ThudoShimmerInherited>()
        ?.animation;
  }

  @override
  State<ThudoShimmerScope> createState() => _ThudoShimmerScopeState();
}

class _ThudoShimmerScopeState extends State<ThudoShimmerScope>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: ThudoMotion.shimmer,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (ThudoMotion.shouldAnimateLoop(context)) {
      if (!_controller.isAnimating) {
        _controller.repeat();
      }
    } else {
      if (_controller.isAnimating) {
        _controller.stop();
      }
      _controller.value = 0.0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _ThudoShimmerInherited(animation: _controller, child: widget.child);
  }
}

class _ThudoShimmerInherited extends InheritedWidget {
  const _ThudoShimmerInherited({
    required this.animation,
    required super.child,
  });

  final Animation<double> animation;

  @override
  bool updateShouldNotify(covariant _ThudoShimmerInherited oldWidget) =>
      oldWidget.animation != animation;
}

/// Shimmering skeleton primitive that automatically synchronizes with an
/// ancestor [ThudoShimmerScope] (or falls back to a local shimmer scope).
class ThudoSkeletonBox extends StatelessWidget {
  const ThudoSkeletonBox({
    super.key,
    this.width,
    required this.height,
    this.radius = ThudoRadius.sm,
    this.borderRadius,
    this.shape = BoxShape.rectangle,
    this.tint,
  });

  final double? width;
  final double height;
  final double radius;
  final BorderRadius? borderRadius;
  final BoxShape shape;
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final shared = ThudoShimmerScope.maybeOf(context);
    if (shared != null) {
      return _ThudoSkeletonPaint(
        animation: shared,
        width: width,
        height: height,
        radius: radius,
        borderRadius: borderRadius,
        shape: shape,
        tint: tint,
      );
    }
    return ThudoShimmerScope(
      child: Builder(
        builder: (innerContext) => _ThudoSkeletonPaint(
          animation: ThudoShimmerScope.maybeOf(innerContext),
          width: width,
          height: height,
          radius: radius,
          borderRadius: borderRadius,
          shape: shape,
          tint: tint,
        ),
      ),
    );
  }
}

class _ThudoSkeletonPaint extends StatelessWidget {
  const _ThudoSkeletonPaint({
    required this.animation,
    required this.width,
    required this.height,
    required this.radius,
    required this.borderRadius,
    required this.shape,
    required this.tint,
  });

  final Animation<double>? animation;
  final double? width;
  final double height;
  final double radius;
  final BorderRadius? borderRadius;
  final BoxShape shape;
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final tokens = ThudoThemeExtension.of(context);
    final rawBase = isDark
        ? tokens.surfaceSubtle.withValues(alpha: 0.92)
        : tokens.surfaceSubtle;
    final baseColor = tint == null
        ? rawBase
        : Color.alphaBlend(
            tint!.withValues(alpha: isDark ? 0.22 : 0.16),
            rawBase,
          );
    final highlightColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.white.withValues(alpha: 0.64);
    final resolvedRadius = shape == BoxShape.circle
        ? null
        : (borderRadius ?? BorderRadius.circular(radius));

    final canAnimate =
        animation != null && ThudoMotion.shouldAnimateLoop(context);

    if (!canAnimate) {
      return Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: baseColor,
          shape: shape,
          borderRadius: resolvedRadius,
        ),
      );
    }

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: animation!,
        builder: (context, _) {
          final slide = -1.45 + animation!.value * 2.9;
          final peak = Color.alphaBlend(highlightColor, baseColor);
          final shoulder = Color.lerp(baseColor, peak, 0.45)!;
          return Container(
            width: width,
            height: height,
            decoration: BoxDecoration(
              shape: shape,
              borderRadius: resolvedRadius,
              gradient: LinearGradient(
                begin: Alignment(slide - 0.65, -0.18),
                end: Alignment(slide + 0.65, 0.18),
                colors: [baseColor, shoulder, peak, shoulder, baseColor],
                stops: const [0.0, 0.34, 0.5, 0.66, 1.0],
              ),
            ),
          );
        },
      ),
    );
  }
}

class ThudoSkeletonLine extends StatelessWidget {
  const ThudoSkeletonLine({
    super.key,
    this.widthFactor = 1.0,
    this.height = 12,
    this.radius = 4,
    this.tint,
  });

  final double widthFactor;
  final double height;
  final double radius;
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final clamped = widthFactor.clamp(0.05, 1.0);
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.hasBoundedWidth) {
          return Align(
            alignment: Alignment.centerLeft,
            child: ThudoSkeletonBox(
              width: constraints.maxWidth * clamped,
              height: height,
              radius: radius,
              tint: tint,
            ),
          );
        }
        return ThudoSkeletonBox(
          width: 120 * clamped,
          height: height,
          radius: radius,
          tint: tint,
        );
      },
    );
  }
}

class ThudoSkeletonCircle extends StatelessWidget {
  const ThudoSkeletonCircle({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return ThudoSkeletonBox(
      width: size,
      height: size,
      shape: BoxShape.circle,
    );
  }
}

class _SkeletonSurfaceCard extends StatelessWidget {
  const _SkeletonSurfaceCard({
    required this.child,
    this.padding = ThudoSpacing.compactCard,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = ThudoThemeExtension.of(context);
    final isLight = theme.brightness == Brightness.light;
    final bg = tokens.surfaceRaised;
    final borderColor = tokens.border.withValues(alpha: isLight ? 0.65 : 0.85);
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: ThudoRadius.large,
        border: Border.all(color: borderColor, width: 1),
      ),
      child: child,
    );
  }
}

/// General-purpose list skeleton matching THUdo's card rows (optional leading
/// accent bar, title/subtitle lines, trailing status pill).
class ThudoListSkeleton extends StatelessWidget {
  const ThudoListSkeleton({
    super.key,
    this.itemCount = 4,
    this.showLeadingAccent = true,
    this.showTrailingPill = true,
    this.dense = false,
  });

  final int itemCount;
  final bool showLeadingAccent;
  final bool showTrailingPill;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    return ThudoShimmerScope(
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < itemCount; i++) ...[
            if (i > 0) SizedBox(height: dense ? ThudoSpacing.xs : ThudoSpacing.sm),
            _SkeletonSurfaceCard(
              padding: dense
                  ? const EdgeInsets.symmetric(horizontal: 12, vertical: 10)
                  : ThudoSpacing.compactCard,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  if (showLeadingAccent) ...[
                    ThudoSkeletonBox(
                      width: 3.5,
                      height: dense ? 30 : 38,
                      radius: 4,
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ThudoSkeletonLine(
                          widthFactor: i.isEven ? 0.74 : 0.62,
                          height: dense ? 12 : 14,
                        ),
                        const SizedBox(height: 8),
                        ThudoSkeletonLine(
                          widthFactor: i.isEven ? 0.48 : 0.56,
                          height: 10,
                        ),
                      ],
                    ),
                  ),
                  if (showTrailingPill) ...[
                    const SizedBox(width: 12),
                    const ThudoSkeletonBox(width: 54, height: 22, radius: 999),
                  ],
                ],
              ),
            ),
          ],
          ],
        ),
      ),
    );
  }
}

/// KPI strip + list skeleton for academic, finance, sports, and workbench tabs.
class ThudoMetricGridSkeleton extends StatelessWidget {
  const ThudoMetricGridSkeleton({
    super.key,
    this.metricCount = 3,
    this.listItemCount = 3,
  });

  final int metricCount;
  final int listItemCount;

  @override
  Widget build(BuildContext context) {
    return ThudoShimmerScope(
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth < 420
                  ? 2
                  : metricCount.clamp(2, 4);
              return Row(
                children: [
                  for (var i = 0; i < cols; i++) ...[
                    if (i > 0) const SizedBox(width: ThudoSpacing.sm),
                    Expanded(
                      child: _SkeletonSurfaceCard(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: const [
                            ThudoSkeletonLine(widthFactor: 0.52, height: 10),
                            SizedBox(height: 10),
                            ThudoSkeletonLine(widthFactor: 0.72, height: 22),
                            SizedBox(height: 8),
                            ThudoSkeletonLine(widthFactor: 0.42, height: 9),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
          if (listItemCount > 0) ...[
            const SizedBox(height: ThudoSpacing.md),
            ThudoListSkeleton(itemCount: listItemCount),
          ],
          ],
        ),
      ),
    );
  }
}

/// Fixed-rhythm skeleton for the 16 Overview & Service Catalog Glance cards.
class ThudoGlanceCardSkeleton extends StatelessWidget {
  const ThudoGlanceCardSkeleton({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    return ThudoShimmerScope(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ThudoSkeletonLine(widthFactor: 0.62, height: 20),
                    SizedBox(height: 7),
                    ThudoSkeletonLine(widthFactor: 0.85, height: 11),
                  ],
                ),
              ),
              if (!compact) ...[
                const SizedBox(width: 10),
                const ThudoSkeletonBox(width: 56, height: 26, radius: 8),
              ],
            ],
          ),
          const SizedBox(height: 10),
          const ThudoSkeletonBox(width: double.infinity, height: 6, radius: 99),
          const SizedBox(height: 8),
          const Row(
            children: [
              ThudoSkeletonCircle(size: 7),
              SizedBox(width: 6),
              ThudoSkeletonBox(width: 72, height: 10, radius: 4),
            ],
          ),
        ],
      ),
    );
  }
}

/// Dialog detail skeleton with minimum height to avoid centered dialog jump.
class ThudoDetailDialogSkeleton extends StatelessWidget {
  const ThudoDetailDialogSkeleton({
    super.key,
    this.minHeight = 220,
    this.lineCount = 5,
  });

  final double minHeight;
  final int lineCount;

  @override
  Widget build(BuildContext context) {
    return ThudoShimmerScope(
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: minHeight),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const ThudoSkeletonLine(widthFactor: 0.72, height: 18),
            const SizedBox(height: 10),
            const Row(
              children: [
                ThudoSkeletonBox(width: 72, height: 20, radius: 999),
                SizedBox(width: 8),
                ThudoSkeletonBox(width: 96, height: 20, radius: 999),
              ],
            ),
            const SizedBox(height: 18),
            for (var i = 0; i < lineCount; i++) ...[
              if (i > 0) const SizedBox(height: 10),
              ThudoSkeletonLine(
                widthFactor: i == lineCount - 1
                    ? 0.52
                    : (i % 3 == 0 ? 0.96 : 0.86),
                height: 12,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Full-page app shell / overview skeleton matching the real landing layout
/// (header + hero countdown card + two-column courses/todos + glance strip).
class ThudoAppShellSkeleton extends StatelessWidget {
  const ThudoAppShellSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ThudoShimmerScope(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 760;
          return SingleChildScrollView(
            padding: const EdgeInsets.all(ThudoSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ThudoSkeletonBox(width: 112, height: 24, radius: 8),
                          SizedBox(height: 8),
                          ThudoSkeletonBox(width: 210, height: 12, radius: 6),
                        ],
                      ),
                    ),
                    ThudoSkeletonBox(width: 84, height: 28, radius: 999),
                    SizedBox(width: 8),
                    ThudoSkeletonCircle(size: 32),
                  ],
                ),
                const SizedBox(height: ThudoSpacing.md),
                // Hero countdown card placeholder matching OverviewHeroCard
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 16,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.primary.withValues(
                      alpha: isDark ? 0.12 : 0.06,
                    ),
                    borderRadius: ThudoRadius.extraLarge,
                    border: Border.all(
                      color: scheme.primary.withValues(
                        alpha: isDark ? 0.24 : 0.16,
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ThudoSkeletonBox(
                              width: 82,
                              height: 20,
                              radius: 999,
                              tint: scheme.primary,
                            ),
                            const SizedBox(height: 10),
                            ThudoSkeletonLine(
                              widthFactor: 0.62,
                              height: 18,
                              tint: scheme.primary,
                            ),
                            const SizedBox(height: 8),
                            const ThudoSkeletonLine(
                              widthFactor: 0.44,
                              height: 11,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      ThudoSkeletonBox(
                        width: 74,
                        height: 36,
                        radius: 12,
                        tint: scheme.primary,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: ThudoSpacing.md),
                if (wide)
                  const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: ThudoListSkeleton(itemCount: 3)),
                      SizedBox(width: ThudoSpacing.md),
                      Expanded(child: ThudoListSkeleton(itemCount: 3)),
                    ],
                  )
                else
                  const ThudoListSkeleton(itemCount: 3),
                const SizedBox(height: ThudoSpacing.lg),
                LayoutBuilder(
                  builder: (context, gridConstraints) {
                    final cols = gridConstraints.maxWidth >= 900
                        ? 3
                        : (gridConstraints.maxWidth >= 520 ? 2 : 1);
                    return Wrap(
                      spacing: ThudoSpacing.sm,
                      runSpacing: ThudoSpacing.sm,
                      children: [
                        for (var i = 0; i < 6; i++)
                          SizedBox(
                            width: (gridConstraints.maxWidth -
                                    ThudoSpacing.sm * (cols - 1)) /
                                cols,
                            child: const _SkeletonSurfaceCard(
                              child: ThudoGlanceCardSkeleton(),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Bespoke skeleton faithfully matching [SemesterSchedulePage]'s week strip
/// (72px week tiles with 7×5 occupancy mini-matrix) and 7-column timetable
/// board (frozen weekday header, 14-period Tsinghua time axis, gridlines, and
/// multi-period left-accent tinted course blocks).
class ThudoScheduleGridSkeleton extends StatelessWidget {
  const ThudoScheduleGridSkeleton({super.key});

  static const _periodCount = 14;

  static const _periodTimes = <String>[
    '08:00',
    '08:50',
    '09:50',
    '10:40',
    '11:30',
    '13:30',
    '14:20',
    '15:20',
    '16:10',
    '17:05',
    '17:55',
    '19:20',
    '20:10',
    '21:00',
  ];

  static const _weekdaysFull = <String>[
    '周一',
    '周二',
    '周三',
    '周四',
    '周五',
    '周六',
    '周日',
  ];

  static const _weekdaysShort = <String>['一', '二', '三', '四', '五', '六', '日'];

  // Realistic Tsinghua timetable course blocks:
  // (day 0..6, startPeriod 0..13, span 2..3, toneIndex 0..3, titleWidth)
  static const _blocks =
      <({int day, int start, int span, int tone, double titleWidth})>[
        (day: 0, start: 0, span: 2, tone: 0, titleWidth: 0.78),
        (day: 0, start: 5, span: 2, tone: 1, titleWidth: 0.68),
        (day: 0, start: 9, span: 2, tone: 2, titleWidth: 0.72),
        (day: 1, start: 2, span: 3, tone: 3, titleWidth: 0.82),
        (day: 1, start: 7, span: 2, tone: 0, titleWidth: 0.64),
        (day: 2, start: 0, span: 2, tone: 2, titleWidth: 0.76),
        (day: 2, start: 2, span: 3, tone: 1, titleWidth: 0.70),
        (day: 2, start: 11, span: 3, tone: 3, titleWidth: 0.74),
        (day: 3, start: 2, span: 2, tone: 0, titleWidth: 0.80),
        (day: 3, start: 5, span: 2, tone: 3, titleWidth: 0.66),
        (day: 3, start: 9, span: 2, tone: 1, titleWidth: 0.72),
        (day: 4, start: 0, span: 2, tone: 1, titleWidth: 0.75),
        (day: 4, start: 5, span: 2, tone: 2, titleWidth: 0.68),
        (day: 5, start: 2, span: 2, tone: 0, titleWidth: 0.62),
      ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final todayColumn = (DateTime.now().weekday - 1).clamp(0, 6);
    final labelHeight = MediaQuery.textScalerOf(context).scale(12) * 1.3;
    final stripHeight = 48 + labelHeight;

    final tones = <Color>[
      scheme.primary,
      scheme.tertiary,
      scheme.secondary,
      const Color(0xFF0E7C66),
    ];

    return ThudoShimmerScope(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1280),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Matches _ScheduleWeekStrip (chevrons + 72px week tiles with 7x5 matrix)
                SizedBox(
                  height: stripHeight,
                  child: Row(
                    children: [
                      SizedBox(
                        width: 34,
                        child: Center(
                          child: Icon(
                            Icons.chevron_left_rounded,
                            size: 20,
                            color: scheme.onSurfaceVariant.withValues(
                              alpha: 0.4,
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, stripConstraints) {
                            const tileWidth = 72.0;
                            final count = math.max(
                              3,
                              (stripConstraints.maxWidth / tileWidth).floor(),
                            );
                            final selectedIdx = math.min(2, count - 1);
                            return Row(
                              children: [
                                for (var i = 0; i < count; i++)
                                  Expanded(
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 2,
                                      ),
                                      child: _ScheduleWeekTileSkeleton(
                                        selected: i == selectedIdx,
                                        seed: i,
                                      ),
                                    ),
                                  ),
                              ],
                            );
                          },
                        ),
                      ),
                      SizedBox(
                        width: 34,
                        child: Center(
                          child: Icon(
                            Icons.chevron_right_rounded,
                            size: 20,
                            color: scheme.onSurfaceVariant.withValues(
                              alpha: 0.4,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                // Matches _ScheduleGrid (bordered full-bleed 7-column timetable)
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final compact = constraints.maxWidth < 620;
                      final axisWidth = compact ? 38.0 : 50.0;
                      final headerHeight = compact ? 44.0 : 52.0;
                      final gridLineColor = scheme.outlineVariant.withValues(
                        alpha: isDark ? 0.45 : 0.6,
                      );
                      final weekdays = compact ? _weekdaysShort : _weekdaysFull;

                      return ClipRRect(
                        borderRadius: ThudoRadius.large,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: scheme.surface,
                            border: Border.all(color: scheme.outlineVariant),
                            borderRadius: ThudoRadius.large,
                          ),
                          child: Column(
                            children: [
                              // Frozen header row matching _FrozenScheduleHeader
                              SizedBox(
                                height: headerHeight,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    border: Border(
                                      bottom: BorderSide(color: gridLineColor),
                                    ),
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      SizedBox(
                                        width: axisWidth,
                                        child: DecoratedBox(
                                          decoration: BoxDecoration(
                                            border: Border(
                                              right: BorderSide(
                                                color: gridLineColor,
                                              ),
                                            ),
                                          ),
                                          child: Center(
                                            child: Icon(
                                              Icons.schedule_outlined,
                                              size: 18,
                                              color: scheme.onSurfaceVariant
                                                  .withValues(alpha: 0.55),
                                            ),
                                          ),
                                        ),
                                      ),
                                      for (var d = 0; d < 7; d++)
                                        Expanded(
                                          child: Container(
                                            decoration: BoxDecoration(
                                              color: d == todayColumn
                                                  ? scheme.primary.withValues(
                                                      alpha: isDark
                                                          ? 0.14
                                                          : 0.07,
                                                    )
                                                  : null,
                                              border: d > 0
                                                  ? Border(
                                                      left: BorderSide(
                                                        color: gridLineColor
                                                            .withValues(
                                                              alpha: 0.45,
                                                            ),
                                                      ),
                                                    )
                                                  : null,
                                            ),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 4,
                                              vertical: 6,
                                            ),
                                            child: Column(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              children: [
                                                Text(
                                                  weekdays[d],
                                                  maxLines: 1,
                                                  overflow: TextOverflow.clip,
                                                  style: theme
                                                      .textTheme
                                                      .labelSmall
                                                      ?.copyWith(
                                                        fontWeight:
                                                            d == todayColumn
                                                            ? FontWeight.w700
                                                            : FontWeight.w500,
                                                        fontSize: compact
                                                            ? 10.5
                                                            : 12,
                                                        color: d == todayColumn
                                                            ? scheme.primary
                                                            : scheme
                                                                  .onSurfaceVariant
                                                                  .withValues(
                                                                    alpha: 0.7,
                                                                  ),
                                                      ),
                                                ),
                                                const SizedBox(height: 4),
                                                ThudoSkeletonBox(
                                                  width: compact ? 18 : 26,
                                                  height: compact ? 7 : 8,
                                                  radius: 99,
                                                  tint: d == todayColumn
                                                      ? scheme.primary
                                                      : null,
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                              // Body: left 14-period time axis + 7-column grid with tinted course blocks
                              Expanded(
                                child: LayoutBuilder(
                                  builder: (context, bodyConstraints) {
                                    final bodyHeight =
                                        bodyConstraints.maxHeight;
                                    final bodyWidth =
                                        (bodyConstraints.maxWidth - axisWidth)
                                            .clamp(0.0, double.infinity);
                                    final rowHeight =
                                        bodyHeight / _periodCount;
                                    final colWidth = bodyWidth / 7;
                                    final showPeriodTime = rowHeight >= 34;

                                    return ClipRect(
                                      child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          // 14-period Tsinghua time axis
                                          SizedBox(
                                            width: axisWidth,
                                            child: DecoratedBox(
                                              decoration: BoxDecoration(
                                                border: Border(
                                                  right: BorderSide(
                                                    color: gridLineColor,
                                                  ),
                                                ),
                                              ),
                                              child: Column(
                                                children: [
                                                  for (
                                                    var p = 0;
                                                    p < _periodCount;
                                                    p++
                                                  )
                                                    Expanded(
                                                      child: Container(
                                                        alignment:
                                                            Alignment.center,
                                                        decoration: BoxDecoration(
                                                          border: p > 0
                                                              ? Border(
                                                                  top: BorderSide(
                                                                    color: gridLineColor
                                                                        .withValues(
                                                                          alpha:
                                                                              (p == 5 ||
                                                                                  p ==
                                                                                      11)
                                                                              ? 0.75
                                                                              : 0.32,
                                                                        ),
                                                                  ),
                                                                )
                                                              : null,
                                                        ),
                                                        child: Column(
                                                          mainAxisSize:
                                                              MainAxisSize.min,
                                                          children: [
                                                            Text(
                                                              '${p + 1}',
                                                              style: theme
                                                                  .textTheme
                                                                  .labelMedium
                                                                  ?.copyWith(
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .w700,
                                                                    fontSize:
                                                                        compact
                                                                        ? 10
                                                                        : 11.5,
                                                                    height: 1.1,
                                                                    color: scheme
                                                                        .onSurfaceVariant
                                                                        .withValues(
                                                                          alpha:
                                                                              0.62,
                                                                        ),
                                                                  ),
                                                            ),
                                                            if (showPeriodTime) ...[
                                                              const SizedBox(
                                                                height: 1,
                                                              ),
                                                              Text(
                                                                _periodTimes[p],
                                                                style: theme
                                                                    .textTheme
                                                                    .labelSmall
                                                                    ?.copyWith(
                                                                      fontSize:
                                                                          compact
                                                                          ? 7.5
                                                                          : 8.5,
                                                                      height:
                                                                          1.1,
                                                                      color: scheme
                                                                          .onSurfaceVariant
                                                                          .withValues(
                                                                            alpha:
                                                                                0.45,
                                                                          ),
                                                                    ),
                                                              ),
                                                            ],
                                                          ],
                                                        ),
                                                      ),
                                                    ),
                                                ],
                                              ),
                                            ),
                                          ),
                                          // 7-day grid body + multi-period course card placeholders
                                          Expanded(
                                            child: Stack(
                                              children: [
                                                Positioned.fill(
                                                  child: CustomPaint(
                                                    painter:
                                                        _ScheduleGridLinesPainter(
                                                          periodCount:
                                                              _periodCount,
                                                          todayColumn:
                                                              todayColumn,
                                                          lineColor:
                                                              gridLineColor
                                                                  .withValues(
                                                                    alpha: 0.35,
                                                                  ),
                                                          sectionLineColor:
                                                              gridLineColor
                                                                  .withValues(
                                                                    alpha: 0.72,
                                                                  ),
                                                          todayFill: scheme
                                                              .primary
                                                              .withValues(
                                                                alpha: isDark
                                                                    ? 0.06
                                                                    : 0.035,
                                                              ),
                                                        ),
                                                  ),
                                                ),
                                                for (final block in _blocks)
                                                  if (rowHeight * block.span >=
                                                          18 &&
                                                      colWidth >= 20)
                                                    Positioned(
                                                      left:
                                                          block.day * colWidth +
                                                          (compact ? 2 : 3.5),
                                                      top:
                                                          block.start *
                                                              rowHeight +
                                                          (compact ? 2 : 3),
                                                      width: math.max(
                                                        0,
                                                        colWidth -
                                                            (compact ? 4 : 7),
                                                      ),
                                                      height: math.max(
                                                        0,
                                                        block.span * rowHeight -
                                                            (compact ? 4 : 6),
                                                      ),
                                                      child:
                                                          _ScheduleCourseCardSkeleton(
                                                            accent:
                                                                tones[block
                                                                        .tone %
                                                                    tones
                                                                        .length],
                                                            titleWidthFactor:
                                                                block
                                                                    .titleWidth,
                                                            compact: compact,
                                                          ),
                                                    ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ScheduleWeekTileSkeleton extends StatelessWidget {
  const _ScheduleWeekTileSkeleton({
    required this.selected,
    required this.seed,
  });

  final bool selected;
  final int seed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: selected
            ? scheme.primaryContainer.withValues(alpha: isDark ? 0.55 : 0.72)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        border: selected
            ? Border.all(
                color: scheme.primary.withValues(alpha: 0.55),
                width: 1.4,
              )
            : null,
      ),
      child: Column(
        children: [
          ThudoSkeletonBox(
            width: 36,
            height: 10,
            radius: 4,
            tint: selected ? scheme.primary : null,
          ),
          const SizedBox(height: 5),
          Expanded(
            child: CustomPaint(
              size: const Size(double.infinity, double.infinity),
              painter: _WeekStripMatrixPainter(
                seed: seed,
                activeColor: selected
                    ? scheme.primary.withValues(alpha: 0.55)
                    : scheme.primary.withValues(alpha: 0.28),
                vacantColor: scheme.outlineVariant.withValues(alpha: 0.45),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WeekStripMatrixPainter extends CustomPainter {
  const _WeekStripMatrixPainter({
    required this.seed,
    required this.activeColor,
    required this.vacantColor,
  });

  final int seed;
  final Color activeColor;
  final Color vacantColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final paint = Paint();
    final cellW = size.width / 7;
    final cellH = size.height / 5;
    for (var row = 0; row < 5; row++) {
      for (var day = 0; day < 7; day++) {
        final isWeekend = day >= 5;
        final hash = (row * 13 + day * 7 + seed * 5) % 11;
        final occupied = isWeekend ? hash == 0 : hash < 4;
        paint.color = occupied ? activeColor : vacantColor;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(
              day * cellW + 0.8,
              row * cellH + 0.8,
              math.max(0, cellW - 1.6),
              math.max(0, cellH - 1.6),
            ),
            const Radius.circular(1.2),
          ),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _WeekStripMatrixPainter oldDelegate) =>
      oldDelegate.seed != seed ||
      oldDelegate.activeColor != activeColor ||
      oldDelegate.vacantColor != vacantColor;
}

class _ScheduleGridLinesPainter extends CustomPainter {
  const _ScheduleGridLinesPainter({
    required this.periodCount,
    required this.todayColumn,
    required this.lineColor,
    required this.sectionLineColor,
    required this.todayFill,
  });

  final int periodCount;
  final int todayColumn;
  final Color lineColor;
  final Color sectionLineColor;
  final Color todayFill;

  @override
  void paint(Canvas canvas, Size size) {
    final colWidth = size.width / 7;
    final rowHeight = size.height / periodCount;

    canvas.drawRect(
      Rect.fromLTWH(todayColumn * colWidth, 0, colWidth, size.height),
      Paint()..color = todayFill,
    );

    final linePaint = Paint()
      ..color = lineColor
      ..strokeWidth = 1;
    final sectionPaint = Paint()
      ..color = sectionLineColor
      ..strokeWidth = 1;

    for (var p = 1; p < periodCount; p++) {
      final y = p * rowHeight;
      final isSectionBreak = p == 5 || p == 11;
      canvas.drawLine(
        Offset(0, y),
        Offset(size.width, y),
        isSectionBreak ? sectionPaint : linePaint,
      );
    }
    for (var d = 1; d < 7; d++) {
      final x = d * colWidth;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), linePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _ScheduleGridLinesPainter oldDelegate) =>
      oldDelegate.periodCount != periodCount ||
      oldDelegate.todayColumn != todayColumn ||
      oldDelegate.lineColor != lineColor ||
      oldDelegate.sectionLineColor != sectionLineColor ||
      oldDelegate.todayFill != todayFill;
}

class _ScheduleCourseCardSkeleton extends StatelessWidget {
  const _ScheduleCourseCardSkeleton({
    required this.accent,
    required this.titleWidthFactor,
    required this.compact,
  });

  final Color accent;
  final double titleWidthFactor;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return LayoutBuilder(
      builder: (context, constraints) {
        final showSecondLine = constraints.maxHeight >= 38;
        final showThirdLine = constraints.maxHeight >= 58;
        return Container(
          decoration: BoxDecoration(
            color: accent.withValues(alpha: isDark ? 0.16 : 0.09),
            borderRadius: BorderRadius.circular(compact ? 6 : 8),
            border: Border.all(
              color: accent.withValues(alpha: isDark ? 0.28 : 0.2),
              width: 0.8,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                width: compact ? 2.5 : 3.5,
                color: accent.withValues(alpha: isDark ? 0.72 : 0.62),
              ),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: compact ? 4 : 7,
                    vertical: compact ? 4 : 6,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.start,
                    children: [
                      ThudoSkeletonLine(
                        widthFactor: titleWidthFactor,
                        height: compact ? 7.5 : 10,
                        radius: 4,
                        tint: accent,
                      ),
                      if (showSecondLine) ...[
                        SizedBox(height: compact ? 4 : 6),
                        ThudoSkeletonLine(
                          widthFactor: (titleWidthFactor - 0.18).clamp(
                            0.35,
                            0.85,
                          ),
                          height: compact ? 6 : 8,
                          radius: 4,
                          tint: accent,
                        ),
                      ],
                      if (showThirdLine) ...[
                        const Spacer(),
                        ThudoSkeletonLine(
                          widthFactor: 0.42,
                          height: 7,
                          radius: 4,
                          tint: accent,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Bespoke skeleton matching [SchoolCalendarPage] (stroked progress ring +
/// tear-off date badges + 7-column academic calendar sheet table).
class ThudoCalendarImageSkeleton extends StatelessWidget {
  const ThudoCalendarImageSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final gridLine = scheme.outlineVariant.withValues(
      alpha: isDark ? 0.4 : 0.55,
    );
    return ThudoShimmerScope(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SkeletonSurfaceCard(
            child: Row(
              children: [
                _SkeletonRingPlaceholder(
                  size: 54,
                  strokeWidth: 5.5,
                  sweepFraction: 0.68,
                  accent: scheme.primary,
                ),
                const SizedBox(width: 14),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ThudoSkeletonLine(widthFactor: 0.48, height: 15),
                      SizedBox(height: 8),
                      ThudoSkeletonLine(widthFactor: 0.72, height: 11),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                for (var i = 0; i < 2; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Container(
                    width: 44,
                    height: 50,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: gridLine),
                    ),
                    child: Column(
                      children: [
                        Container(
                          height: 13,
                          color: scheme.primary.withValues(
                            alpha: isDark ? 0.35 : 0.22,
                          ),
                        ),
                        const Expanded(
                          child: Center(
                            child: ThudoSkeletonBox(
                              width: 22,
                              height: 14,
                              radius: 4,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: ThudoSpacing.md),
          Expanded(
            child: _SkeletonSurfaceCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Row(
                    children: [
                      ThudoSkeletonBox(width: 164, height: 18, radius: 6),
                      Spacer(),
                      ThudoSkeletonBox(width: 78, height: 14, radius: 6),
                    ],
                  ),
                  const SizedBox(height: 14),
                  // 7-column calendar table header
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        const SizedBox(width: 34),
                        for (var d = 0; d < 7; d++)
                          const Expanded(
                            child: Center(
                              child: ThudoSkeletonBox(
                                width: 22,
                                height: 10,
                                radius: 4,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Divider(height: 1, color: gridLine),
                  Expanded(
                    child: Column(
                      children: [
                        for (var r = 0; r < 6; r++)
                          Expanded(
                            child: Container(
                              decoration: BoxDecoration(
                                border: r > 0
                                    ? Border(top: BorderSide(color: gridLine))
                                    : null,
                              ),
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: 34,
                                    child: Center(
                                      child: ThudoSkeletonBox(
                                        width: 18,
                                        height: 10,
                                        radius: 4,
                                        tint: r == 2 ? scheme.primary : null,
                                      ),
                                    ),
                                  ),
                                  for (var d = 0; d < 7; d++)
                                    Expanded(
                                      child: Center(
                                        child: ThudoSkeletonBox(
                                          width: (r == 2 && d == 3) ? 26 : 18,
                                          height: (r == 2 && d == 3) ? 20 : 12,
                                          radius: (r == 2 && d == 3) ? 6 : 4,
                                          tint: (r == 2 && d == 3)
                                              ? scheme.primary
                                              : null,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Bespoke skeleton matching gauge + trend workspaces (Electricity, CampusCard,
/// LibrarySeat, Registrar GPA).
class ThudoGaugeWorkspaceSkeleton extends StatelessWidget {
  const ThudoGaugeWorkspaceSkeleton({super.key, this.listCount = 3});

  final int listCount;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ThudoShimmerScope(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SkeletonSurfaceCard(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                _SkeletonRingPlaceholder(
                  size: 86,
                  strokeWidth: 8,
                  sweepFraction: 0.62,
                  openArc: true,
                  accent: scheme.primary,
                ),
                const SizedBox(width: 18),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ThudoSkeletonLine(widthFactor: 0.42, height: 12),
                      SizedBox(height: 10),
                      ThudoSkeletonLine(widthFactor: 0.58, height: 26),
                      SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          ThudoSkeletonBox(width: 68, height: 22, radius: 999),
                          ThudoSkeletonBox(width: 84, height: 22, radius: 999),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: ThudoSpacing.md),
          _SkeletonSurfaceCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const ThudoSkeletonLine(widthFactor: 0.32, height: 13),
                const SizedBox(height: 14),
                SizedBox(
                  height: 98,
                  width: double.infinity,
                  child: CustomPaint(
                    painter: _SkeletonSparklinePainter(
                      lineColor: scheme.primary.withValues(
                        alpha: isDark ? 0.36 : 0.28,
                      ),
                      fillColor: scheme.primary.withValues(
                        alpha: isDark ? 0.10 : 0.07,
                      ),
                      gridColor: scheme.outlineVariant.withValues(alpha: 0.4),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (listCount > 0) ...[
            const SizedBox(height: ThudoSpacing.md),
            ThudoListSkeleton(itemCount: listCount, dense: true),
          ],
        ],
      ),
    );
  }
}

class _SkeletonRingPlaceholder extends StatelessWidget {
  const _SkeletonRingPlaceholder({
    required this.size,
    required this.strokeWidth,
    required this.sweepFraction,
    required this.accent,
    this.openArc = false,
  });

  final double size;
  final double strokeWidth;
  final double sweepFraction;
  final Color accent;
  final bool openArc;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final track = Theme.of(context).colorScheme.outlineVariant.withValues(
      alpha: isDark ? 0.35 : 0.5,
    );
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: Size.square(size),
            painter: _SkeletonRingPainter(
              strokeWidth: strokeWidth,
              sweepFraction: sweepFraction,
              openArc: openArc,
              trackColor: track,
              activeColor: accent.withValues(alpha: isDark ? 0.38 : 0.28),
            ),
          ),
          ThudoSkeletonBox(width: size * 0.38, height: 12, radius: 4),
        ],
      ),
    );
  }
}

class _SkeletonRingPainter extends CustomPainter {
  const _SkeletonRingPainter({
    required this.strokeWidth,
    required this.sweepFraction,
    required this.openArc,
    required this.trackColor,
    required this.activeColor,
  });

  final double strokeWidth;
  final double sweepFraction;
  final bool openArc;
  final Color trackColor;
  final Color activeColor;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final inset = rect.deflate(strokeWidth / 2);
    final startAngle = openArc ? math.pi * 0.78 : -math.pi / 2;
    final totalSweep = openArc ? math.pi * 1.44 : math.pi * 2;
    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    final activePaint = Paint()
      ..color = activeColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(inset, startAngle, totalSweep, false, trackPaint);
    canvas.drawArc(
      inset,
      startAngle,
      totalSweep * sweepFraction,
      false,
      activePaint,
    );
  }

  @override
  bool shouldRepaint(covariant _SkeletonRingPainter oldDelegate) =>
      oldDelegate.strokeWidth != strokeWidth ||
      oldDelegate.sweepFraction != sweepFraction ||
      oldDelegate.openArc != openArc ||
      oldDelegate.trackColor != trackColor ||
      oldDelegate.activeColor != activeColor;
}

class _SkeletonSparklinePainter extends CustomPainter {
  const _SkeletonSparklinePainter({
    required this.lineColor,
    required this.fillColor,
    required this.gridColor,
  });

  final Color lineColor;
  final Color fillColor;
  final Color gridColor;

  static const _points = <double>[0.62, 0.48, 0.56, 0.32, 0.40, 0.24, 0.34];

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (var i = 1; i <= 3; i++) {
      final y = size.height * i / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final path = Path();
    final stepX = size.width / (_points.length - 1);
    for (var i = 0; i < _points.length; i++) {
      final pt = Offset(i * stepX, size.height * _points[i]);
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
      } else {
        final prev = Offset((i - 1) * stepX, size.height * _points[i - 1]);
        final midX = (prev.dx + pt.dx) / 2;
        path.cubicTo(midX, prev.dy, midX, pt.dy, pt.dx, pt.dy);
      }
    }

    final fillPath = Path.from(path)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(fillPath, Paint()..color = fillColor);
    canvas.drawPath(
      path,
      Paint()
        ..color = lineColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _SkeletonSparklinePainter oldDelegate) =>
      oldDelegate.lineColor != lineColor ||
      oldDelegate.fillColor != fillColor ||
      oldDelegate.gridColor != gridColor;
}

/// Bespoke skeleton matching [LaundryPage]'s building summary + machine tile grid.
class ThudoLaundryGridSkeleton extends StatelessWidget {
  const ThudoLaundryGridSkeleton({super.key, this.tileCount = 6});

  final int tileCount;

  @override
  Widget build(BuildContext context) {
    return ThudoShimmerScope(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SkeletonSurfaceCard(
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    ThudoSkeletonLine(widthFactor: 0.38, height: 16),
                    Spacer(),
                    ThudoSkeletonBox(width: 64, height: 22, radius: 999),
                  ],
                ),
                SizedBox(height: 12),
                ThudoSkeletonBox(
                  width: double.infinity,
                  height: 8,
                  radius: 99,
                ),
              ],
            ),
          ),
          const SizedBox(height: ThudoSpacing.md),
          LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth >= 720
                  ? 3
                  : (constraints.maxWidth >= 420 ? 2 : 1);
              final width =
                  (constraints.maxWidth - ThudoSpacing.sm * (cols - 1)) / cols;
              return Wrap(
                spacing: ThudoSpacing.sm,
                runSpacing: ThudoSpacing.sm,
                children: [
                  for (var i = 0; i < tileCount; i++)
                    SizedBox(
                      width: width,
                      child: const _SkeletonSurfaceCard(
                        padding: EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                ThudoSkeletonCircle(size: 10),
                                SizedBox(width: 8),
                                Expanded(
                                  child: ThudoSkeletonLine(
                                    widthFactor: 0.65,
                                    height: 13,
                                  ),
                                ),
                                ThudoSkeletonBox(
                                  width: 44,
                                  height: 18,
                                  radius: 999,
                                ),
                              ],
                            ),
                            SizedBox(height: 10),
                            ThudoSkeletonLine(widthFactor: 0.5, height: 10),
                            SizedBox(height: 8),
                            ThudoSkeletonBox(
                              width: double.infinity,
                              height: 5,
                              radius: 99,
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

/// Bespoke skeleton matching Empty Classrooms & Sports Heatmap Matrix grids.
class ThudoClassroomMatrixSkeleton extends StatelessWidget {
  const ThudoClassroomMatrixSkeleton({super.key, this.rows = 5, this.cols = 6});

  final int rows;
  final int cols;

  @override
  Widget build(BuildContext context) {
    return ThudoShimmerScope(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SkeletonSurfaceCard(
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ThudoSkeletonLine(widthFactor: 0.4, height: 13),
                SizedBox(height: 10),
                ThudoSkeletonBox(
                  width: double.infinity,
                  height: 10,
                  radius: 99,
                ),
              ],
            ),
          ),
          const SizedBox(height: ThudoSpacing.md),
          _SkeletonSurfaceCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                for (var r = 0; r < rows; r++) ...[
                  if (r > 0) const SizedBox(height: 8),
                  Row(
                    children: [
                      const ThudoSkeletonBox(width: 58, height: 28, radius: 6),
                      const SizedBox(width: 10),
                      for (var c = 0; c < cols; c++) ...[
                        if (c > 0) const SizedBox(width: 6),
                        const Expanded(
                          child: ThudoSkeletonBox(height: 28, radius: 6),
                        ),
                      ],
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Bespoke skeleton matching Finance tabs (KPI row + monthly bar chart + rows).
class ThudoFinanceTabSkeleton extends StatelessWidget {
  const ThudoFinanceTabSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    const barHeights = [54.0, 82.0, 68.0, 96.0, 74.0, 88.0, 60.0];
    final scheme = Theme.of(context).colorScheme;
    final gridColor = scheme.outlineVariant.withValues(alpha: 0.4);
    return ThudoShimmerScope(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ThudoMetricGridSkeleton(metricCount: 3, listItemCount: 0),
          const SizedBox(height: ThudoSpacing.md),
          _SkeletonSurfaceCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const ThudoSkeletonLine(widthFactor: 0.34, height: 13),
                const SizedBox(height: 14),
                SizedBox(
                  height: 112,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            for (var g = 0; g < 4; g++)
                              Divider(height: 1, color: gridColor),
                          ],
                        ),
                      ),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          for (var i = 0; i < barHeights.length; i++) ...[
                            if (i > 0) const SizedBox(width: 10),
                            Expanded(
                              child: ThudoSkeletonBox(
                                height: barHeights[i],
                                borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(6),
                                ),
                                tint: i == 3 ? scheme.primary : null,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    for (var i = 0; i < barHeights.length; i++) ...[
                      if (i > 0) const SizedBox(width: 10),
                      const Expanded(
                        child: Center(
                          child: ThudoSkeletonBox(
                            width: 24,
                            height: 8,
                            radius: 4,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: ThudoSpacing.md),
          const ThudoListSkeleton(itemCount: 3, dense: true),
        ],
      ),
    );
  }
}

/// Bespoke skeleton matching News / Events feeds (optional banner + thumbnail cards).
class ThudoNewsFeedSkeleton extends StatelessWidget {
  const ThudoNewsFeedSkeleton({
    super.key,
    this.showBanner = false,
    this.itemCount = 4,
  });

  final bool showBanner;
  final int itemCount;

  @override
  Widget build(BuildContext context) {
    return ThudoShimmerScope(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showBanner) ...[
            const ThudoSkeletonBox(
              width: double.infinity,
              height: 148,
              radius: ThudoRadius.lg,
            ),
            const SizedBox(height: ThudoSpacing.md),
          ],
          for (var i = 0; i < itemCount; i++) ...[
            if (i > 0) const SizedBox(height: ThudoSpacing.sm),
            _SkeletonSurfaceCard(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ThudoSkeletonLine(
                          widthFactor: i.isEven ? 0.88 : 0.76,
                          height: 14,
                        ),
                        const SizedBox(height: 8),
                        const ThudoSkeletonLine(widthFactor: 0.94, height: 11),
                        const SizedBox(height: 6),
                        const Row(
                          children: [
                            ThudoSkeletonBox(width: 56, height: 16, radius: 99),
                            SizedBox(width: 8),
                            ThudoSkeletonBox(width: 68, height: 12, radius: 4),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  const ThudoSkeletonBox(width: 72, height: 54, radius: 8),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Bespoke skeleton matching split-pane master-detail views (Yuketang, Mail, Learn).
class ThudoSplitPaneSkeleton extends StatelessWidget {
  const ThudoSplitPaneSkeleton({super.key, this.wideBreakpoint = 760});

  final double wideBreakpoint;

  @override
  Widget build(BuildContext context) {
    return ThudoShimmerScope(
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < wideBreakpoint) {
            return const ThudoListSkeleton(itemCount: 5);
          }
          return const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 280,
                child: ThudoListSkeleton(
                  itemCount: 5,
                  dense: true,
                  showTrailingPill: false,
                ),
              ),
              SizedBox(width: ThudoSpacing.md),
              Expanded(child: ThudoDetailDialogSkeleton(minHeight: 340)),
            ],
          );
        },
      ),
    );
  }
}
