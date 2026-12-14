import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../../../core/design_system/thudo_motion.dart';
import '../../../core/design_system/thudo_radius.dart';
import '../../../data/campus_clock.dart';

/// A presentation point projected from one validated campus-card transaction.
/// [campusTime] stores the campus wall-clock fields in a UTC DateTime so that
/// the graph is stable when the device is travelling in another timezone.
@immutable
class CampusCardBalanceTrendPoint {
  const CampusCardBalanceTrendPoint({
    required this.campusTime,
    required this.balanceCents,
  });

  final DateTime campusTime;
  final BigInt balanceCents;

  /// Projects a timestamp already validated by the Rust campus-card parser.
  /// Naive ledger timestamps are campus wall time; offset-bearing values are
  /// converted to campus time before plotting.
  static CampusCardBalanceTrendPoint? fromLedger({
    required String occurredAt,
    required BigInt balanceCents,
  }) {
    final campusTime = parseCampusLedgerTime(occurredAt);
    return campusTime == null
        ? null
        : CampusCardBalanceTrendPoint(
            campusTime: campusTime,
            balanceCents: balanceCents,
          );
  }
}

/// A compact balance graph made only from the transaction rows already read
/// for the current date range. It does not request or infer missing history.
class CampusCardBalanceTrend extends StatelessWidget {
  const CampusCardBalanceTrend({super.key, required this.points});

  final List<CampusCardBalanceTrendPoint> points;

  @override
  Widget build(BuildContext context) {
    final ordered = points.indexed.toList()
      ..sort((a, b) {
        final byTime = a.$2.campusTime.compareTo(b.$2.campusTime);
        return byTime == 0 ? a.$1.compareTo(b.$1) : byTime;
      });
    final values = ordered.map((entry) => entry.$2).toList(growable: false);
    if (values.length < 2) return const SizedBox.shrink();

    var minimum = values.first.balanceCents;
    var maximum = minimum;
    for (final point in values.skip(1)) {
      if (point.balanceCents < minimum) minimum = point.balanceCents;
      if (point.balanceCents > maximum) maximum = point.balanceCents;
    }

    final scheme = Theme.of(context).colorScheme;
    final lowTime = values.first.campusTime;
    final highTime = values.last.campusTime;
    final label = [
      '校园卡余额走势，显示当前返回的 ${values.length} 条流水。',
      '最低余额 ${_formatCents(minimum)}，最高余额 ${_formatCents(maximum)}。',
      '时间从 ${_formatTime(lowTime)} 到 ${_formatTime(highTime)}。',
    ].join();

    return Semantics(
      container: true,
      label: label,
      child: ExcludeSemantics(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLow,
            borderRadius: ThudoRadius.large,
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 11),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.show_chart_rounded,
                      size: 18,
                      color: scheme.primary,
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        '余额走势',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                    Text(
                      '${values.length} 个余额点',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _RangeLabel(
                        title: '最低',
                        value: _formatCents(minimum),
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    Expanded(
                      child: _RangeLabel(
                        title: '最高',
                        value: _formatCents(maximum),
                        color: scheme.primary,
                        alignEnd: true,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                SizedBox(
                  height: 84,
                  width: double.infinity,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween<double>(begin: 0.0, end: 1.0),
                    duration: ThudoMotion.isTestBinding
                        ? Duration.zero
                        : ThudoMotion.durationOf(context, ThudoMotion.slow),
                    curve: ThudoMotion.standard,
                    builder: (context, reveal, _) => CustomPaint(
                      key: const ValueKey('campus-card-balance-trend-plot'),
                      painter: _BalanceTrendPainter(
                        points: values,
                        minimum: minimum,
                        maximum: maximum,
                        gridColor: scheme.outlineVariant,
                        lineColor: scheme.primary,
                        revealProgress: reveal,
                      ),
                    ),
                  ),
                ),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _formatTime(lowTime),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _formatTime(highTime),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.end,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static String _formatCents(BigInt cents) {
    final negative = cents.isNegative;
    final absolute = cents.abs();
    final yuan = absolute ~/ BigInt.from(100);
    final remainder = (absolute % BigInt.from(100)).toString().padLeft(2, '0');
    return '${negative ? '-' : ''}¥$yuan.$remainder';
  }

  static String _formatTime(DateTime campusTime) =>
      DateFormat('M/d HH:mm').format(campusTime);
}

class _RangeLabel extends StatelessWidget {
  const _RangeLabel({
    required this.title,
    required this.value,
    required this.color,
    this.alignEnd = false,
  });

  final String title;
  final String value;
  final Color color;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: alignEnd
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: alignEnd ? TextAlign.end : TextAlign.start,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
            color: color,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _BalanceTrendPainter extends CustomPainter {
  const _BalanceTrendPainter({
    required this.points,
    required this.minimum,
    required this.maximum,
    required this.gridColor,
    required this.lineColor,
    this.revealProgress = 1.0,
  });

  final List<CampusCardBalanceTrendPoint> points;
  final BigInt minimum;
  final BigInt maximum;
  final Color gridColor;
  final Color lineColor;
  final double revealProgress;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2 || size.isEmpty) return;

    const insetX = 5.0;
    const insetY = 7.0;
    final chart = Rect.fromLTRB(
      insetX,
      insetY,
      size.width - insetX,
      size.height - insetY,
    );
    if (chart.width <= 0 || chart.height <= 0) return;

    final gridPaint = Paint()
      ..color = gridColor.withValues(alpha: 0.6)
      ..strokeWidth = 1;
    for (var line = 0; line < 3; line++) {
      final y = chart.top + chart.height * line / 2;
      canvas.drawLine(Offset(chart.left, y), Offset(chart.right, y), gridPaint);
    }

    final firstMillis = points.first.campusTime.millisecondsSinceEpoch;
    final lastMillis = points.last.campusTime.millisecondsSinceEpoch;
    final timeSpan = (lastMillis - firstMillis).toDouble();
    final balanceSpan = (maximum - minimum).toDouble();
    final linePath = Path();
    final locations = <Offset>[];

    for (var index = 0; index < points.length; index++) {
      final point = points[index];
      final ratioX = timeSpan == 0
          ? index / (points.length - 1)
          : (point.campusTime.millisecondsSinceEpoch - firstMillis) / timeSpan;
      final ratioY = balanceSpan == 0
          ? 0.5
          : (point.balanceCents - minimum).toDouble() / balanceSpan;
      final location = Offset(
        chart.left + chart.width * ratioX,
        chart.bottom - chart.height * ratioY,
      );
      locations.add(location);
      if (index == 0) {
        linePath.moveTo(location.dx, location.dy);
      } else {
        linePath.lineTo(location.dx, location.dy);
      }
    }

    final clampedReveal = revealProgress.clamp(0.0, 1.0);
    canvas.save();
    if (clampedReveal < 1.0) {
      canvas.clipRect(
        Rect.fromLTRB(
          0,
          0,
          chart.left + chart.width * clampedReveal + insetX,
          size.height,
        ),
      );
    }

    final fillPath = Path.from(linePath)
      ..lineTo(locations.last.dx, chart.bottom)
      ..lineTo(locations.first.dx, chart.bottom)
      ..close();
    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          lineColor.withValues(alpha: 0.2),
          lineColor.withValues(alpha: 0.01),
        ],
      ).createShader(chart);
    canvas.drawPath(fillPath, fillPaint);

    final strokePaint = Paint()
      ..color = lineColor
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    canvas.drawPath(linePath, strokePaint);

    final dotPaint = Paint()..color = lineColor;
    for (var index = 0; index < locations.length; index++) {
      final isLatest = index == locations.length - 1;
      canvas.drawCircle(locations[index], isLatest ? 4 : 2.4, dotPaint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _BalanceTrendPainter oldDelegate) =>
      !listEquals(oldDelegate.points, points) ||
      oldDelegate.minimum != minimum ||
      oldDelegate.maximum != maximum ||
      oldDelegate.gridColor != gridColor ||
      oldDelegate.lineColor != lineColor ||
      oldDelegate.revealProgress != revealProgress;
}
