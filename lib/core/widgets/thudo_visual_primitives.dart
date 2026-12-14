import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../design_system/thudo_motion.dart';
import '../design_system/thudo_radius.dart';
import '../design_system/thudo_spacing.dart';
import '../design_system/thudo_theme_extension.dart';

enum ThudoStatusTone { primary, success, warning, danger, info, neutral }

enum ThudoPillVariant { tonal, outlined, solid }

({Color accent, Color onSolid, bool isNeutral}) _resolveToneColors(
  BuildContext context,
  ThudoStatusTone tone,
  Color? customColor,
) {
  final scheme = Theme.of(context).colorScheme;
  if (customColor != null) {
    final onCustom =
        ThemeData.estimateBrightnessForColor(customColor) == Brightness.dark
        ? Colors.white
        : Colors.black87;
    return (accent: customColor, onSolid: onCustom, isNeutral: false);
  }
  final tokens = ThudoThemeExtension.of(context);
  return switch (tone) {
    ThudoStatusTone.primary => (
      accent: scheme.primary,
      onSolid: scheme.onPrimary,
      isNeutral: false,
    ),
    ThudoStatusTone.success => (
      accent: tokens.success,
      onSolid: tokens.onSuccess,
      isNeutral: false,
    ),
    ThudoStatusTone.warning => (
      accent: tokens.warning,
      onSolid: tokens.onWarning,
      isNeutral: false,
    ),
    ThudoStatusTone.danger => (
      accent: tokens.danger,
      onSolid: tokens.onDanger,
      isNeutral: false,
    ),
    ThudoStatusTone.info => (
      accent: tokens.info,
      onSolid: tokens.onInfo,
      isNeutral: false,
    ),
    ThudoStatusTone.neutral => (
      accent: scheme.onSurfaceVariant,
      onSolid: scheme.surface,
      isNeutral: true,
    ),
  };
}

/// Unified status pill supporting tonal, outlined, and solid visual variants.
class ThudoStatusPill extends StatelessWidget {
  const ThudoStatusPill({
    super.key,
    this.icon,
    required this.label,
    this.tone = ThudoStatusTone.neutral,
    this.variant = ThudoPillVariant.tonal,
    this.compact = false,
    this.expand = false,
    this.onTap,
    this.customColor,
  });

  final IconData? icon;
  final String label;
  final ThudoStatusTone tone;
  final ThudoPillVariant variant;
  final bool compact;
  final bool expand;
  final VoidCallback? onTap;
  final Color? customColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final resolved = _resolveToneColors(context, tone, customColor);

    final Color backgroundColor;
    final Color foregroundColor;
    final BorderSide borderSide;

    switch (variant) {
      case ThudoPillVariant.tonal:
        backgroundColor = resolved.isNeutral
            ? scheme.surfaceContainerHigh
            : resolved.accent.withValues(alpha: isDark ? 0.20 : 0.12);
        foregroundColor = resolved.accent;
        borderSide = BorderSide(
          color: resolved.isNeutral
              ? scheme.outlineVariant.withValues(alpha: isDark ? 0.50 : 0.65)
              : resolved.accent.withValues(alpha: isDark ? 0.28 : 0.16),
          width: 0.75,
        );
      case ThudoPillVariant.outlined:
        backgroundColor = Colors.transparent;
        foregroundColor = resolved.accent;
        borderSide = BorderSide(
          color: resolved.isNeutral
              ? scheme.outlineVariant
              : resolved.accent.withValues(alpha: isDark ? 0.55 : 0.45),
          width: 1,
        );
      case ThudoPillVariant.solid:
        backgroundColor = resolved.accent;
        foregroundColor = resolved.onSolid;
        borderSide = BorderSide.none;
    }

    final padding = compact
        ? const EdgeInsets.symmetric(horizontal: 7, vertical: 3)
        : const EdgeInsets.symmetric(horizontal: 10, vertical: 5);
    final iconSize = compact ? 12.0 : 14.0;
    final iconGap = compact ? 4.0 : 5.0;
    final baseStyle = compact
        ? theme.textTheme.labelSmall
        : theme.textTheme.labelMedium;
    final textStyle = (baseStyle ?? const TextStyle()).copyWith(
      color: foregroundColor,
      fontSize: compact ? 11 : 12,
      fontWeight: FontWeight.w600,
      height: 1.15,
    );

    final content = Padding(
      padding: padding,
      child: Row(
        mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment:
            expand ? MainAxisAlignment.center : MainAxisAlignment.start,
        children: [
          if (icon != null) ...[
            Icon(icon, size: iconSize, color: foregroundColor),
            SizedBox(width: iconGap),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              softWrap: false,
              style: textStyle,
            ),
          ),
        ],
      ),
    );

    final decoration = ShapeDecoration(
      color: backgroundColor,
      shape: StadiumBorder(side: borderSide),
    );

    if (onTap == null) {
      return DecoratedBox(decoration: decoration, child: content);
    }

    return Material(
      color: Colors.transparent,
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: decoration,
        child: InkWell(
          onTap: onTap,
          customBorder: const StadiumBorder(),
          child: content,
        ),
      ),
    );
  }
}

/// Parameterized arc, semi-arc, or full-ring gauge rendered with [CustomPainter].
class ThudoArcGauge extends StatelessWidget {
  const ThudoArcGauge({
    super.key,
    required this.value,
    this.size = 64,
    this.strokeWidth = 6,
    this.startAngle = -math.pi / 2,
    this.sweepAngle = math.pi * 2,
    required this.activeColor,
    this.trackColor,
    this.gradient,
    this.center,
    this.roundedCaps = true,
  });

  final double value;
  final double size;
  final double strokeWidth;
  final double startAngle;
  final double sweepAngle;
  final Color activeColor;
  final Color? trackColor;
  final Gradient? gradient;
  final Widget? center;
  final bool roundedCaps;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final resolvedTrackColor =
        trackColor ??
        theme.colorScheme.outlineVariant.withValues(alpha: isDark ? 0.36 : 0.48);

    final targetValue = value.clamp(0.0, 1.0);
    final duration = ThudoMotion.isTestBinding
        ? Duration.zero
        : ThudoMotion.durationOf(context, ThudoMotion.slow);

    return SizedBox.square(
      dimension: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0.0, end: targetValue),
              duration: duration,
              curve: ThudoMotion.standard,
              builder: (context, animatedValue, _) => CustomPaint(
                painter: _ThudoArcGaugePainter(
                  value: animatedValue,
                  strokeWidth: strokeWidth,
                  startAngle: startAngle,
                  sweepAngle: sweepAngle,
                  activeColor: activeColor,
                  trackColor: resolvedTrackColor,
                  gradient: gradient,
                  roundedCaps: roundedCaps,
                ),
              ),
            ),
          ),
          ?center,
        ],
      ),
    );
  }
}

class _ThudoArcGaugePainter extends CustomPainter {
  const _ThudoArcGaugePainter({
    required this.value,
    required this.strokeWidth,
    required this.startAngle,
    required this.sweepAngle,
    required this.activeColor,
    required this.trackColor,
    required this.gradient,
    required this.roundedCaps,
  });

  final double value;
  final double strokeWidth;
  final double startAngle;
  final double sweepAngle;
  final Color activeColor;
  final Color trackColor;
  final Gradient? gradient;
  final bool roundedCaps;

  @override
  void paint(Canvas canvas, Size size) {
    final inset = strokeWidth / 2;
    if (size.width <= strokeWidth || size.height <= strokeWidth) {
      return;
    }
    final rect = Rect.fromLTWH(
      inset,
      inset,
      size.width - strokeWidth,
      size.height - strokeWidth,
    );
    final cap = roundedCaps ? StrokeCap.round : StrokeCap.butt;

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = cap;

    canvas.drawArc(rect, startAngle, sweepAngle, false, trackPaint);

    if (value <= 0) {
      return;
    }

    final activeSweep = sweepAngle * value;
    final activePaint = Paint()
      ..color = activeColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = cap;

    if (gradient != null) {
      activePaint.shader = gradient!.createShader(rect);
    }

    canvas.drawArc(rect, startAngle, activeSweep, false, activePaint);
  }

  @override
  bool shouldRepaint(covariant _ThudoArcGaugePainter oldDelegate) {
    return oldDelegate.value != value ||
        oldDelegate.strokeWidth != strokeWidth ||
        oldDelegate.startAngle != startAngle ||
        oldDelegate.sweepAngle != sweepAngle ||
        oldDelegate.activeColor != activeColor ||
        oldDelegate.trackColor != trackColor ||
        oldDelegate.gradient != gradient ||
        oldDelegate.roundedCaps != roundedCaps;
  }
}

/// Convenience 360-degree progress ring over [ThudoArcGauge] with optional center text or widget.
class ThudoProgressRing extends StatelessWidget {
  const ThudoProgressRing({
    super.key,
    required this.value,
    this.size = 48,
    this.strokeWidth = 5,
    this.activeColor,
    this.trackColor,
    this.gradient,
    this.center,
    this.centerText,
    this.centerTextStyle,
    this.roundedCaps = true,
  });

  final double value;
  final double size;
  final double strokeWidth;
  final Color? activeColor;
  final Color? trackColor;
  final Gradient? gradient;
  final Widget? center;
  final String? centerText;
  final TextStyle? centerTextStyle;
  final bool roundedCaps;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final resolvedActive = activeColor ?? theme.colorScheme.primary;
    final resolvedCenter =
        center ??
        (centerText == null
            ? null
            : Text(
                centerText!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style:
                    centerTextStyle ??
                    theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.onSurface,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
              ));

    return ThudoArcGauge(
      value: value,
      size: size,
      strokeWidth: strokeWidth,
      startAngle: -math.pi / 2,
      sweepAngle: math.pi * 2,
      activeColor: resolvedActive,
      trackColor: trackColor,
      gradient: gradient,
      center: resolvedCenter,
      roundedCaps: roundedCaps,
    );
  }
}

@immutable
class ThudoSegment {
  const ThudoSegment({
    required this.value,
    required this.color,
    this.label,
    this.onTap,
  });

  final double value;
  final Color color;
  final String? label;
  final VoidCallback? onTap;
}

/// Rounded multi-segment horizontal bar with optional legend.
class ThudoSegmentedBar extends StatelessWidget {
  const ThudoSegmentedBar({
    super.key,
    required this.segments,
    this.total,
    this.height = 8,
    this.gap = 2,
    this.borderRadius = 4,
    this.trackColor,
    this.showLegend = false,
  });

  final List<ThudoSegment> segments;
  final double? total;
  final double height;
  final double gap;
  final double borderRadius;
  final Color? trackColor;
  final bool showLegend;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final resolvedTrack =
        trackColor ??
        theme.colorScheme.outlineVariant.withValues(alpha: isDark ? 0.35 : 0.45);
    final activeSegments = segments.where((s) => s.value > 0).toList();
    final sum = activeSegments.fold<double>(0, (acc, s) => acc + s.value);
    final effectiveTotal = total != null && total! > sum ? total! : sum;

    final Widget bar;
    if (sum <= 0) {
      bar = Container(
        height: height,
        decoration: BoxDecoration(
          color: resolvedTrack,
          borderRadius: BorderRadius.circular(borderRadius),
        ),
      );
    } else {
      final children = <Widget>[];
      for (var i = 0; i < activeSegments.length; i++) {
        if (i > 0 && gap > 0) {
          children.add(SizedBox(width: gap));
        }
        final seg = activeSegments[i];
        final flex = (seg.value / effectiveTotal * 1000).round().clamp(1, 1000);
        final segWidget = Container(
          height: height,
          decoration: BoxDecoration(
            color: seg.color,
            borderRadius: BorderRadius.circular(borderRadius),
          ),
        );
        children.add(
          Expanded(
            flex: flex,
            child: seg.onTap == null
                ? segWidget
                : MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      onTap: seg.onTap,
                      behavior: HitTestBehavior.opaque,
                      child: segWidget,
                    ),
                  ),
          ),
        );
      }
      if (effectiveTotal > sum) {
        if (gap > 0) {
          children.add(SizedBox(width: gap));
        }
        final remainingFlex = ((effectiveTotal - sum) / effectiveTotal * 1000)
            .round()
            .clamp(1, 1000);
        children.add(
          Expanded(
            flex: remainingFlex,
            child: Container(
              height: height,
              decoration: BoxDecoration(
                color: resolvedTrack,
                borderRadius: BorderRadius.circular(borderRadius),
              ),
            ),
          ),
        );
      }
      final barRow = Row(children: children);
      final duration = ThudoMotion.isTestBinding
          ? Duration.zero
          : ThudoMotion.durationOf(context, ThudoMotion.slow);
      bar = duration == Duration.zero
          ? barRow
          : TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0.0, end: 1.0),
              duration: duration,
              curve: ThudoMotion.standard,
              child: barRow,
              builder: (context, progress, child) => ClipRect(
                child: Align(
                  alignment: Alignment.centerLeft,
                  widthFactor: progress.clamp(0.0, 1.0),
                  child: child,
                ),
              ),
            );
    }

    final legendSegments = segments
        .where((s) => s.label != null && s.label!.isNotEmpty)
        .toList();

    if (!showLegend || legendSegments.isEmpty) {
      return bar;
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        bar,
        const SizedBox(height: ThudoSpacing.xs),
        Wrap(
          spacing: ThudoSpacing.sm,
          runSpacing: ThudoSpacing.xxs,
          children: [
            for (final seg in legendSegments)
              _ThudoSegmentLegendItem(segment: seg),
          ],
        ),
      ],
    );
  }
}

class _ThudoSegmentLegendItem extends StatelessWidget {
  const _ThudoSegmentLegendItem({required this.segment});

  final ThudoSegment segment;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final row = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(
            color: segment.color,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 5),
        Text(
          segment.label!,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
    if (segment.onTap == null) {
      return row;
    }
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: segment.onTap,
        behavior: HitTestBehavior.opaque,
        child: row,
      ),
    );
  }
}

/// Tactile tear-off calendar badge with accented header strip and tabular date text.
class ThudoTearOffDateBadge extends StatelessWidget {
  const ThudoTearOffDateBadge({
    super.key,
    required this.topLabel,
    required this.dayText,
    this.bottomLabel,
    required this.accentColor,
    this.width = 48,
    this.compact = false,
  });

  final String topLabel;
  final String dayText;
  final String? bottomLabel;
  final Color accentColor;
  final double width;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = ThudoThemeExtension.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final headerTextColor =
        ThemeData.estimateBrightnessForColor(accentColor) == Brightness.dark
        ? Colors.white
        : Colors.black87;
    final radius = BorderRadius.circular(compact ? 9 : 11);

    return Container(
      width: width,
      decoration: BoxDecoration(
        color: tokens.surfaceRaised,
        borderRadius: radius,
        border: Border.all(
          color: accentColor.withValues(alpha: isDark ? 0.36 : 0.24),
          width: 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: accentColor,
            padding: EdgeInsets.symmetric(
              horizontal: 4,
              vertical: compact ? 2 : 3,
            ),
            alignment: Alignment.center,
            child: Text(
              topLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: headerTextColor,
                fontSize: compact ? 9 : 10,
                fontWeight: FontWeight.w700,
                height: 1.1,
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: 4,
              vertical: compact ? 4 : 6,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  dayText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontSize: compact ? 15 : 18,
                    fontWeight: FontWeight.w700,
                    height: 1.05,
                    color: theme.colorScheme.onSurface,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                if (bottomLabel != null && bottomLabel!.isNotEmpty) ...[
                  const SizedBox(height: 1),
                  Text(
                    bottomLabel!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: compact ? 9 : 10,
                      height: 1.1,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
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

/// Axis-free smooth sparkline with subtle vertical gradient fill and glowing end dot.
class ThudoMiniSparkline extends StatelessWidget {
  const ThudoMiniSparkline({
    super.key,
    required this.values,
    required this.lineColor,
    this.width = 96,
    this.height = 28,
    this.thresholdValue,
    this.thresholdColor,
  });

  final List<double> values;
  final Color lineColor;
  final double width;
  final double height;
  final double? thresholdValue;
  final Color? thresholdColor;

  @override
  Widget build(BuildContext context) {
    final duration = ThudoMotion.isTestBinding
        ? Duration.zero
        : ThudoMotion.durationOf(context, ThudoMotion.slow);
    final resolvedThresholdColor =
        thresholdColor ?? lineColor.withValues(alpha: 0.45);
    return SizedBox(
      width: width,
      height: height,
      child: duration == Duration.zero
          ? CustomPaint(
              painter: _ThudoMiniSparklinePainter(
                values: values,
                lineColor: lineColor,
                thresholdValue: thresholdValue,
                thresholdColor: resolvedThresholdColor,
              ),
            )
          : TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0.0, end: 1.0),
              duration: duration,
              curve: ThudoMotion.standard,
              builder: (context, progress, _) => ClipRect(
                child: Align(
                  alignment: Alignment.centerLeft,
                  widthFactor: progress.clamp(0.02, 1.0),
                  child: CustomPaint(
                    size: Size(width, height),
                    painter: _ThudoMiniSparklinePainter(
                      values: values,
                      lineColor: lineColor,
                      thresholdValue: thresholdValue,
                      thresholdColor: resolvedThresholdColor,
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}

class _ThudoMiniSparklinePainter extends CustomPainter {
  const _ThudoMiniSparklinePainter({
    required this.values,
    required this.lineColor,
    required this.thresholdValue,
    required this.thresholdColor,
  });

  final List<double> values;
  final Color lineColor;
  final double? thresholdValue;
  final Color thresholdColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) {
      return;
    }

    const padX = 4.0;
    const padY = 4.5;
    final usableW = math.max(1.0, size.width - padX * 2);
    final usableH = math.max(1.0, size.height - padY * 2);

    if (values.isEmpty) {
      final baselinePaint = Paint()
        ..color = lineColor.withValues(alpha: 0.25)
        ..strokeWidth = 1.5
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
        Offset(padX, size.height / 2),
        Offset(size.width - padX, size.height / 2),
        baselinePaint,
      );
      return;
    }

    var minV = values.first;
    var maxV = values.first;
    for (final v in values) {
      if (v < minV) minV = v;
      if (v > maxV) maxV = v;
    }
    if (thresholdValue != null) {
      if (thresholdValue! < minV) minV = thresholdValue!;
      if (thresholdValue! > maxV) maxV = thresholdValue!;
    }
    final range = maxV - minV;

    double mapY(double v) {
      if (range <= 1e-9) {
        return padY + usableH * 0.5;
      }
      final t = ((v - minV) / range).clamp(0.0, 1.0);
      return padY + usableH * (1.0 - t);
    }

    if (thresholdValue != null) {
      final ty = mapY(thresholdValue!);
      final dashPaint = Paint()
        ..color = thresholdColor
        ..strokeWidth = 1.0
        ..style = PaintingStyle.stroke;
      const dashWidth = 3.0;
      const dashGap = 3.0;
      var x = padX;
      final endX = size.width - padX;
      while (x < endX) {
        final nextX = math.min(x + dashWidth, endX);
        canvas.drawLine(Offset(x, ty), Offset(nextX, ty), dashPaint);
        x += dashWidth + dashGap;
      }
    }

    final points = <Offset>[];
    if (values.length == 1) {
      final y = mapY(values.first);
      points.add(Offset(padX, y));
      points.add(Offset(size.width - padX, y));
    } else {
      final stepX = usableW / (values.length - 1);
      for (var i = 0; i < values.length; i++) {
        points.add(Offset(padX + stepX * i, mapY(values[i])));
      }
    }

    final linePath = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 0; i < points.length - 1; i++) {
      final p0 = points[i];
      final p1 = points[i + 1];
      final midX = (p0.dx + p1.dx) / 2;
      linePath.cubicTo(midX, p0.dy, midX, p1.dy, p1.dx, p1.dy);
    }

    final fillPath = Path.from(linePath)
      ..lineTo(points.last.dx, size.height)
      ..lineTo(points.first.dx, size.height)
      ..close();

    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          lineColor.withValues(alpha: 0.24),
          lineColor.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height))
      ..style = PaintingStyle.fill;
    canvas.drawPath(fillPath, fillPaint);

    final strokePaint = Paint()
      ..color = lineColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(linePath, strokePaint);

    final last = points.last;
    canvas.drawCircle(
      last,
      4.5,
      Paint()..color = lineColor.withValues(alpha: 0.24),
    );
    canvas.drawCircle(last, 2.3, Paint()..color = lineColor);
  }

  @override
  bool shouldRepaint(covariant _ThudoMiniSparklinePainter oldDelegate) {
    if (oldDelegate.lineColor != lineColor ||
        oldDelegate.thresholdValue != thresholdValue ||
        oldDelegate.thresholdColor != thresholdColor ||
        oldDelegate.values.length != values.length) {
      return true;
    }
    for (var i = 0; i < values.length; i++) {
      if (oldDelegate.values[i] != values[i]) {
        return true;
      }
    }
    return false;
  }
}

/// Compact rounded square or circular dot matrix for machine or week status.
class ThudoDotMatrix extends StatelessWidget {
  const ThudoDotMatrix({
    super.key,
    required this.dotColors,
    this.dotSize = 8,
    this.spacing = 4,
    this.maxPerRow = 8,
    this.circular = false,
  });

  final List<Color> dotColors;
  final double dotSize;
  final double spacing;
  final int maxPerRow;
  final bool circular;

  @override
  Widget build(BuildContext context) {
    if (dotColors.isEmpty) {
      return const SizedBox.shrink();
    }
    final perRow = math.max(1, maxPerRow);
    final rows = <Widget>[];
    final dotRadius = circular ? null : BorderRadius.circular(dotSize * 0.28);

    for (var i = 0; i < dotColors.length; i += perRow) {
      if (rows.isNotEmpty) {
        rows.add(SizedBox(height: spacing));
      }
      final end = math.min(i + perRow, dotColors.length);
      final rowDots = <Widget>[];
      for (var j = i; j < end; j++) {
        if (j > i) {
          rowDots.add(SizedBox(width: spacing));
        }
        rowDots.add(
          AnimatedContainer(
            duration: ThudoMotion.durationOf(context, ThudoMotion.fast),
            curve: ThudoMotion.standard,
            width: dotSize,
            height: dotSize,
            decoration: BoxDecoration(
              color: dotColors[j],
              shape: circular ? BoxShape.circle : BoxShape.rectangle,
              borderRadius: dotRadius,
            ),
          ),
        );
      }
      rows.add(Row(mainAxisSize: MainAxisSize.min, children: rowDots));
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: rows,
    );
  }
}

/// Animated breathing status indicator dot.
class ThudoPulseDot extends StatefulWidget {
  const ThudoPulseDot({
    super.key,
    required this.color,
    this.size = 8,
    this.animate = true,
  });

  final Color color;
  final double size;
  final bool animate;

  @override
  State<ThudoPulseDot> createState() => _ThudoPulseDotState();
}

class _ThudoPulseDotState extends State<ThudoPulseDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _animating = false;

  void _syncAnimation() {
    final shouldRun = widget.animate && ThudoMotion.shouldAnimateLoop(context);
    if (shouldRun == _animating) {
      return;
    }
    _animating = shouldRun;
    if (shouldRun) {
      _controller.repeat();
    } else {
      _controller.stop();
      _controller.value = 0.0;
    }
  }

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant ThudoPulseDot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animate != oldWidget.animate) {
      _syncAnimation();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final outerSize = widget.size * 2;
    final coreDot = Container(
      width: widget.size,
      height: widget.size,
      decoration: BoxDecoration(
        color: widget.color,
        shape: BoxShape.circle,
      ),
    );
    return RepaintBoundary(
      child: SizedBox.square(
        dimension: outerSize,
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (_animating)
              AnimatedBuilder(
                animation: _controller,
                child: coreDot,
                builder: (context, child) {
                  final t = Curves.easeOut.transform(_controller.value);
                  final scale = 1.0 + t;
                  final alpha = (1.0 - t) * 0.45;
                  return Stack(
                    alignment: Alignment.center,
                    children: [
                      Transform.scale(
                        scale: scale,
                        child: Container(
                          width: widget.size,
                          height: widget.size,
                          decoration: BoxDecoration(
                            color: widget.color.withValues(alpha: alpha),
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                      child!,
                    ],
                  );
                },
              )
            else ...[
              if (widget.animate)
                Container(
                  width: widget.size * 1.65,
                  height: widget.size * 1.65,
                  decoration: BoxDecoration(
                    color: widget.color.withValues(alpha: 0.22),
                    shape: BoxShape.circle,
                  ),
                ),
              coreDot,
            ],
          ],
        ),
      ),
    );
  }
}

/// Warm empty-state card with dual-ring soft icon container and optional action.
class ThudoEmptyStateCard extends StatelessWidget {
  const ThudoEmptyStateCard({
    super.key,
    this.icon = Icons.inbox_outlined,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
    this.accentColor,
    this.compact = false,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Color? accentColor;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final accent = accentColor ?? scheme.primary;
    return _ThudoStateCard(
      icon: icon,
      title: title,
      subtitle: subtitle,
      actionLabel: actionLabel,
      onAction: onAction,
      accentColor: accent,
      backgroundColor: tokens.surfaceSubtle,
      borderColor: scheme.outlineVariant.withValues(alpha: 0.7),
      compact: compact,
    );
  }
}

/// Warm error-state card with dual-ring soft icon container and optional retry action.
class ThudoErrorStateCard extends StatelessWidget {
  const ThudoErrorStateCard({
    super.key,
    this.icon = Icons.error_outline_rounded,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
    this.compact = false,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tokens = ThudoThemeExtension.of(context);
    final danger = tokens.danger;
    return _ThudoStateCard(
      icon: icon,
      title: title,
      subtitle: subtitle,
      actionLabel: actionLabel,
      onAction: onAction,
      accentColor: danger,
      backgroundColor: danger.withValues(alpha: isDark ? 0.10 : 0.05),
      borderColor: danger.withValues(alpha: isDark ? 0.30 : 0.22),
      compact: compact,
    );
  }
}

class _ThudoStateCard extends StatelessWidget {
  const _ThudoStateCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.actionLabel,
    required this.onAction,
    required this.accentColor,
    required this.backgroundColor,
    required this.borderColor,
    required this.compact,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Color accentColor;
  final Color backgroundColor;
  final Color borderColor;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final outerRing = compact ? 44.0 : 56.0;
    final innerRing = compact ? 32.0 : 40.0;
    final iconSize = compact ? 18.0 : 22.0;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        horizontal: compact ? ThudoSpacing.md : ThudoSpacing.lg,
        vertical: compact ? ThudoSpacing.md : ThudoSpacing.lg,
      ),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: ThudoRadius.large,
        border: Border.all(color: borderColor, width: 1),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: outerRing,
            height: outerRing,
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: isDark ? 0.12 : 0.08),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Container(
              width: innerRing,
              height: innerRing,
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: isDark ? 0.22 : 0.14),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Icon(icon, size: iconSize, color: accentColor),
            ),
          ),
          SizedBox(height: compact ? ThudoSpacing.xs : ThudoSpacing.sm),
          Text(
            title,
            textAlign: TextAlign.center,
            style:
                (compact
                        ? theme.textTheme.titleSmall
                        : theme.textTheme.titleMedium)
                    ?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: theme.colorScheme.onSurface,
                    ),
          ),
          if (subtitle != null && subtitle!.isNotEmpty) ...[
            const SizedBox(height: ThudoSpacing.xxs),
            Text(
              subtitle!,
              textAlign: TextAlign.center,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          if (actionLabel != null && onAction != null) ...[
            SizedBox(height: compact ? ThudoSpacing.sm : ThudoSpacing.md),
            SizedBox(
              width: double.infinity,
              child: ThudoStatusPill(
                label: actionLabel!,
                customColor: accentColor,
                variant: ThudoPillVariant.tonal,
                compact: compact,
                expand: true,
                onTap: onAction,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
