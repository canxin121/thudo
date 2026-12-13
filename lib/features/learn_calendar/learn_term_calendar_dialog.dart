import 'package:material_ui/material_ui.dart';

import 'package:thudo/core/core.dart';

import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/features/services/widgets/service_action_views.dart';

/// The date range and teaching-week calculation are supplied by Rust's
/// authenticated Learn read. This page only presents the verified result.
class LearnTermCalendarDialog extends StatelessWidget {
  const LearnTermCalendarDialog({
    super.key,
    required this.gateway,
    this.onSessionExpired,
    this.onRequestError,
  });

  final LearnCalendarRuntimeGateway gateway;
  final VoidCallback? onSessionExpired;
  final void Function(Object error)? onRequestError;

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final width = (screen.width * 0.86).clamp(320.0, 640.0);
    final height = (screen.height * 0.78).clamp(380.0, 540.0);

    return ServiceActionDialog<LearnTermCalendar>(
      title: '网络学堂 · 学期时间线',
      width: width,
      height: height,
      load: () async =>
          validateLearnTermCalendar(await gateway.loadLearnTermCalendar()),
      errorMessage: (_) => '网络学堂学期日历读取失败，请检查会话后重试',
      onError: onRequestError,
      onSessionExpired: onSessionExpired,
      contentBuilder: (context, calendar) => ListView(
        children: [
          _CurrentTermProgressCard(term: calendar.current),
          const SizedBox(height: 14),
          _TermCard(term: calendar.current, heading: '当前学期', highlight: true),
          const SizedBox(height: 16),
          Text('后续学期', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          if (calendar.upcoming.isEmpty)
            const Text('网络学堂当前未提供后续学期时间')
          else
            for (final term in calendar.upcoming) ...[
              _TermCard(term: term, heading: term.label),
              const SizedBox(height: 8),
            ],
        ],
      ),
    );
  }
}

class _CurrentTermProgressCard extends StatelessWidget {
  const _CurrentTermProgressCard({required this.term});

  final LearnTerm term;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final start = DateTime.tryParse(term.startDate);
    final end = DateTime.tryParse(term.endDate);
    final firstDay = DateTime.tryParse(term.firstDay) ?? start;

    double progress = 0;
    int percent = 0;
    String remainingLabel = '学期进行中';
    String weekLabel = '共 ${term.weekCount} 周';

    if (start != null && end != null && !end.isBefore(start)) {
      final totalDays = end.difference(start).inDays.clamp(1, 10000);
      if (today.isBefore(start)) {
        progress = 0;
        percent = 0;
        remainingLabel = '距开学还有 ${start.difference(today).inDays} 天';
      } else if (today.isAfter(end)) {
        progress = 1;
        percent = 100;
        remainingLabel = '本学期已结束';
      } else {
        final elapsed = today.difference(start).inDays;
        final remaining = end.difference(today).inDays;
        progress = (elapsed / totalDays).clamp(0.0, 1.0);
        percent = (progress * 100).round();
        remainingLabel = '剩余 $remaining 天';
      }
    }

    if (firstDay != null && term.weekCount > 0) {
      final diffDays = today.difference(firstDay).inDays;
      if (diffDays < 0) {
        weekLabel = '尚未开课 · 共 ${term.weekCount} 周';
      } else {
        final week = (diffDays ~/ 7) + 1;
        if (week > term.weekCount) {
          weekLabel = '第 ${term.weekCount} / ${term.weekCount} 周（已结课）';
        } else {
          weekLabel = '第 $week / ${term.weekCount} 周';
        }
      }
    }

    return ThudoSurface(
      key: const ValueKey<String>('learn-term-progress-card'),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.timeline_rounded, size: 18, color: scheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '当前学期进度',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.12),
                  borderRadius: ThudoRadius.pillRadius,
                ),
                child: Text(
                  '$percent%',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 8,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  weekLabel,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                remainingLabel,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TermCard extends StatelessWidget {
  const _TermCard({
    required this.term,
    required this.heading,
    this.highlight = false,
  });

  final LearnTerm term;
  final String heading;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ThudoSurface(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  heading,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: highlight ? FontWeight.w700 : FontWeight.w600,
                  ),
                ),
              ),
              Text(
                term.id,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.65),
                ),
              ),
            ],
          ),
          if (heading != term.label) ...[
            const SizedBox(height: 4),
            Text(
              term.label,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          const SizedBox(height: 8),
          Text('学期日期：${term.startDate} 至 ${term.endDate}'),
          const SizedBox(height: 2),
          Text(
            '教学周起点：${term.firstDay} · 共 ${term.weekCount} 周',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
