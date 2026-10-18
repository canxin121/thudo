import 'package:flutter/material.dart';

import 'package:shuimuli/data/campus_runtime.dart';
import 'package:shuimuli/features/services/widgets/service_action_views.dart';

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
  Widget build(BuildContext context) => ServiceActionDialog<LearnTermCalendar>(
    title: '网络学堂 · 学期时间线',
    width: 620,
    height: 480,
    load: () async =>
        validateLearnTermCalendar(await gateway.loadLearnTermCalendar()),
    errorMessage: (_) => '网络学堂学期日历读取失败，请检查会话后重试',
    onError: onRequestError,
    onSessionExpired: onSessionExpired,
    contentBuilder: (_, calendar) => ListView(
      children: [
        const Text('实时读取 · 网络学堂当前及后续学期'),
        const SizedBox(height: 12),
        _TermCard(term: calendar.current, heading: '当前学期'),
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

class _TermCard extends StatelessWidget {
  const _TermCard({required this.term, required this.heading});

  final LearnTerm term;
  final String heading;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(heading, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          if (heading != term.label) Text(term.label),
          Text(term.id),
          const SizedBox(height: 8),
          Text('学期日期：${term.startDate} 至 ${term.endDate}'),
          Text('教学周起点：${term.firstDay} · 共 ${term.weekCount} 周'),
        ],
      ),
    ),
  );
}
