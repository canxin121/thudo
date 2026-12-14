import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../../../core/design_system/thudo_motion.dart';
import '../../../core/design_system/thudo_radius.dart';
import '../../../data/campus_clock.dart';

/// One confirmed payment row projected into campus-local chart coordinates.
@immutable
class ElectricityPaymentTrendPoint {
  const ElectricityPaymentTrendPoint({
    required this.campusTime,
    required this.amount,
  });

  final DateTime campusTime;
  final double amount;

  static ElectricityPaymentTrendPoint? fromLedger({
    required String occurredAt,
    required double amount,
  }) {
    final campusTime = parseCampusLedgerTime(occurredAt);
    if (campusTime == null || !amount.isFinite) return null;
    return ElectricityPaymentTrendPoint(campusTime: campusTime, amount: amount);
  }
}

/// A line chart of successful payment amounts already returned by the service.
/// It does not estimate electricity usage or request extra history.
class ElectricityPaymentTrend extends StatelessWidget {
  const ElectricityPaymentTrend({super.key, required this.points});

  final List<ElectricityPaymentTrendPoint> points;

  @override
  Widget build(BuildContext context) {
    final ordered = points.indexed.toList()
      ..sort((a, b) {
        final byTime = a.$2.campusTime.compareTo(b.$2.campusTime);
        return byTime == 0 ? a.$1.compareTo(b.$1) : byTime;
      });
    final values = ordered.map((entry) => entry.$2).toList(growable: false);
    if (values.length < 2) return const SizedBox.shrink();

    var minimum = values.first.amount;
    var maximum = minimum;
    for (final point in values.skip(1)) {
      if (point.amount < minimum) minimum = point.amount;
      if (point.amount > maximum) maximum = point.amount;
    }

    final scheme = Theme.of(context).colorScheme;
    final lowTime = values.first.campusTime;
    final highTime = values.last.campusTime;
    final label = [
      '宿舍电费缴费金额走势，显示当前返回的 ${values.length} 条成功记录，不代表实际用电量。',
      '最低金额 ${_formatAmount(minimum)}，最高金额 ${_formatAmount(maximum)}。',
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
                      color: scheme.tertiary,
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        '缴费金额走势',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                    Text(
                      '${values.length} 条成功记录',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '只显示服务确认成功的缴费，不代表实时用电量',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _PaymentRangeLabel(
                        title: '最低金额',
                        value: _formatAmount(minimum),
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    Expanded(
                      child: _PaymentRangeLabel(
                        title: '最高金额',
                        value: _formatAmount(maximum),
                        color: scheme.tertiary,
                        alignEnd: true,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                SizedBox(
                  height: 76,
                  width: double.infinity,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween<double>(begin: 0.0, end: 1.0),
                    duration: ThudoMotion.isTestBinding
                        ? Duration.zero
                        : ThudoMotion.durationOf(context, ThudoMotion.slow),
                    curve: ThudoMotion.standard,
                    builder: (context, reveal, _) => CustomPaint(
                      key: const ValueKey('electricity-payment-trend-plot'),
                      painter: _ElectricityPaymentTrendPainter(
                        points: values,
                        minimum: minimum,
                        maximum: maximum,
                        gridColor: scheme.outlineVariant,
                        lineColor: scheme.tertiary,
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

  static String _formatAmount(double amount) {
    final absolute = amount.abs().toStringAsFixed(2);
    return amount.isNegative ? '-¥$absolute' : '¥$absolute';
  }

  static String _formatTime(DateTime campusTime) =>
      DateFormat('M/d HH:mm').format(campusTime);
}

class _PaymentRangeLabel extends StatelessWidget {
  const _PaymentRangeLabel({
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

class _ElectricityPaymentTrendPainter extends CustomPainter {
  const _ElectricityPaymentTrendPainter({
    required this.points,
    required this.minimum,
    required this.maximum,
    required this.gridColor,
    required this.lineColor,
    this.revealProgress = 1.0,
  });

  final List<ElectricityPaymentTrendPoint> points;
  final double minimum;
  final double maximum;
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
    final amountSpan = maximum - minimum;
    final linePath = Path();
    final locations = <Offset>[];

    for (var index = 0; index < points.length; index++) {
      final point = points[index];
      final ratioX = timeSpan == 0
          ? index / (points.length - 1)
          : (point.campusTime.millisecondsSinceEpoch - firstMillis) / timeSpan;
      final ratioY = amountSpan == 0
          ? 0.5
          : (point.amount - minimum) / amountSpan;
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
      canvas.drawCircle(
        locations[index],
        index == locations.length - 1 ? 4 : 2.4,
        dotPaint,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ElectricityPaymentTrendPainter oldDelegate) =>
      !listEquals(oldDelegate.points, points) ||
      oldDelegate.minimum != minimum ||
      oldDelegate.maximum != maximum ||
      oldDelegate.gridColor != gridColor ||
      oldDelegate.lineColor != lineColor ||
      oldDelegate.revealProgress != revealProgress;
}
