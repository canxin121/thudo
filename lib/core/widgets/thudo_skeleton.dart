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
    this.shape = BoxShape.rectangle,
  });

  final double? width;
  final double height;
  final double radius;
  final BoxShape shape;

  @override
  Widget build(BuildContext context) {
    final shared = ThudoShimmerScope.maybeOf(context);
    if (shared != null) {
      return _ThudoSkeletonPaint(
        animation: shared,
        width: width,
        height: height,
        radius: radius,
        shape: shape,
      );
    }
    return ThudoShimmerScope(
      child: Builder(
        builder: (innerContext) => _ThudoSkeletonPaint(
          animation: ThudoShimmerScope.maybeOf(innerContext),
          width: width,
          height: height,
          radius: radius,
          shape: shape,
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
    required this.shape,
  });

  final Animation<double>? animation;
  final double? width;
  final double height;
  final double radius;
  final BoxShape shape;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final tokens = ThudoThemeExtension.of(context);
    final baseColor = isDark
        ? tokens.surfaceSubtle.withValues(alpha: 0.92)
        : tokens.surfaceSubtle;
    final highlightColor = isDark
        ? Colors.white.withValues(alpha: 0.085)
        : Colors.white.withValues(alpha: 0.68);
    final borderRadius =
        shape == BoxShape.circle ? null : BorderRadius.circular(radius);

    final canAnimate =
        animation != null && ThudoMotion.shouldAnimateLoop(context);

    if (!canAnimate) {
      return Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: baseColor,
          shape: shape,
          borderRadius: borderRadius,
        ),
      );
    }

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: animation!,
        builder: (context, _) {
          final slide = -1.35 + animation!.value * 2.7;
          return Container(
            width: width,
            height: height,
            decoration: BoxDecoration(
              shape: shape,
              borderRadius: borderRadius,
              gradient: LinearGradient(
                begin: Alignment(slide - 0.55, -0.2),
                end: Alignment(slide + 0.55, 0.2),
                colors: [
                  baseColor,
                  Color.alphaBlend(highlightColor, baseColor),
                  baseColor,
                ],
                stops: const [0.1, 0.5, 0.9],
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
  });

  final double widthFactor;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return FractionallySizedBox(
      alignment: Alignment.centerLeft,
      widthFactor: widthFactor.clamp(0.05, 1.0),
      child: ThudoSkeletonBox(height: height, radius: radius),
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

/// Full-page app shell / overview skeleton matching the real landing layout.
class ThudoAppShellSkeleton extends StatelessWidget {
  const ThudoAppShellSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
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
                          ThudoSkeletonBox(width: 140, height: 24, radius: 8),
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
                const SizedBox(height: ThudoSpacing.lg),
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

/// Bespoke skeleton matching [SemesterSchedulePage]'s week strip + 7-column grid.
class ThudoScheduleGridSkeleton extends StatelessWidget {
  const ThudoScheduleGridSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return ThudoShimmerScope(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Top toolbar + week strip
          Row(
            children: [
              const ThudoSkeletonBox(width: 128, height: 32, radius: 10),
              const SizedBox(width: 10),
              const ThudoSkeletonBox(width: 72, height: 32, radius: 999),
              const Spacer(),
              const ThudoSkeletonBox(width: 60, height: 30, radius: 8),
              const SizedBox(width: 8),
              const ThudoSkeletonBox(width: 60, height: 30, radius: 8),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 42,
            child: Row(
              children: [
                for (var i = 0; i < 7; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  const Expanded(
                    child: ThudoSkeletonBox(height: 36, radius: 10),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          // 7-column timetable grid with staggered course block placeholders
          Expanded(
            child: _SkeletonSurfaceCard(
              padding: const EdgeInsets.all(12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Time axis
                  SizedBox(
                    width: 28,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        for (var i = 0; i < 7; i++)
                          const ThudoSkeletonBox(
                            width: 22,
                            height: 10,
                            radius: 4,
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  // 7 day columns
                  for (var d = 0; d < 7; d++) ...[
                    if (d > 0) const SizedBox(width: 6),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const ThudoSkeletonBox(height: 20, radius: 6),
                          const SizedBox(height: 10),
                          if (d % 2 == 0) ...[
                            const ThudoSkeletonBox(height: 76, radius: 10),
                            const SizedBox(height: 28),
                            const ThudoSkeletonBox(height: 92, radius: 10),
                          ] else ...[
                            const SizedBox(height: 36),
                            const ThudoSkeletonBox(height: 84, radius: 10),
                            const SizedBox(height: 22),
                            const ThudoSkeletonBox(height: 64, radius: 10),
                          ],
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Bespoke skeleton matching [SchoolCalendarPage] (summary ring + date badges + sheet).
class ThudoCalendarImageSkeleton extends StatelessWidget {
  const ThudoCalendarImageSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return ThudoShimmerScope(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SkeletonSurfaceCard(
            child: Row(
              children: [
                const ThudoSkeletonCircle(size: 52),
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
                  const ThudoSkeletonBox(width: 44, height: 50, radius: 10),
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
                      ThudoSkeletonBox(width: 160, height: 18, radius: 6),
                      Spacer(),
                      ThudoSkeletonBox(width: 80, height: 14, radius: 6),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Expanded(
                    child: GridView.builder(
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 4,
                        mainAxisSpacing: 10,
                        crossAxisSpacing: 10,
                        childAspectRatio: 1.5,
                      ),
                      itemCount: 12,
                      itemBuilder: (_, _) =>
                          const ThudoSkeletonBox(height: 48, radius: 8),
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
    return ThudoShimmerScope(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SkeletonSurfaceCard(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                const ThudoSkeletonCircle(size: 88),
                const SizedBox(width: 18),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ThudoSkeletonLine(widthFactor: 0.42, height: 12),
                      SizedBox(height: 10),
                      ThudoSkeletonLine(widthFactor: 0.58, height: 26),
                      SizedBox(height: 10),
                      Row(
                        children: [
                          ThudoSkeletonBox(width: 68, height: 22, radius: 999),
                          SizedBox(width: 8),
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
              children: const [
                ThudoSkeletonLine(widthFactor: 0.32, height: 13),
                SizedBox(height: 14),
                ThudoSkeletonBox(
                  width: double.infinity,
                  height: 112,
                  radius: 10,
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

/// Bespoke skeleton matching Finance tabs (KPI row + monthly stacked bar chart + rows).
class ThudoFinanceTabSkeleton extends StatelessWidget {
  const ThudoFinanceTabSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    const barHeights = [54.0, 82.0, 68.0, 96.0, 74.0, 88.0, 60.0];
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
                const SizedBox(height: 16),
                SizedBox(
                  height: 110,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (var i = 0; i < barHeights.length; i++) ...[
                        if (i > 0) const SizedBox(width: 10),
                        Expanded(
                          child: ThudoSkeletonBox(
                            height: barHeights[i],
                            radius: 6,
                          ),
                        ),
                      ],
                    ],
                  ),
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
