import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thukit/learn.dart' as sdk;
import 'package:thukit/registrar_calendar.dart' as calendar_sdk;

import 'package:thudo/core/core.dart' hide ThudoSurface, ThudoSurfaceTone;

import 'package:thudo/data/campus_clock.dart';
import 'package:thudo/data/thukit_failure.dart';
import 'package:thudo/features/overview/widgets/overview_components.dart'
    hide ThudoStatusPill;
import 'package:thudo/features/services/widgets/service_action_views.dart';
import 'package:thudo/state/thukit_learn_controller.dart';
import 'package:thudo/state/thukit_registrar_controller.dart';

/// The date range and teaching-week calculation are supplied by Rust's
/// authenticated Learn read. This page only presents the verified result.
class LearnTermCalendarDialog extends ConsumerWidget {
  const LearnTermCalendarDialog({
    super.key,
    this.gateway,
    this.onSessionExpired,
    this.onRequestError,
    this.learnActions,
    this.savePathPicker,
  });

  /// Deprecated: retained only for call-site compatibility until Wave 3.
  final Object? gateway;
  final VoidCallback? onSessionExpired;
  final void Function(Object error)? onRequestError;

  /// Optional `package:thukit/learn.dart` action surface for `.ics` export.
  final ThuKitLearnActions? learnActions;

  /// Override only for deterministic widget tests; production uses `file_selector`.
  final Future<String?> Function(String suggestedName)? savePathPicker;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final screen = MediaQuery.sizeOf(context);
    final width = (screen.width * 0.88).clamp(320.0, 860.0);
    final height = (screen.height * 0.82).clamp(380.0, 620.0);

    return ServiceActionDialog<calendar_sdk.LearnTermCalendar>(
      title: '网络学堂 · 学期时间线',
      width: width,
      height: height,
      load: () async {
        final read = await ref.read(thuKitRegistrarReadProvider.future);
        final result = await read.learnTerms();
        return result.data;
      },
      errorMessage: (error) => error is ThuKitFailure
          ? thuKitErrorMessage(error)
          : learnFailureMessage(error),
      onError: onRequestError,
      onSessionExpired: onSessionExpired,
      contentBuilder: (context, calendar) => LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 600;
          final showTwoColumnTerms = constraints.maxWidth >= 540;
          final upcoming = calendar.upcoming;
          final upcomingCards = [
            for (final term in upcoming)
              _TermCard(term: term, heading: term.label),
          ];

          return ListView(
            children: [
              if (isWide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 3,
                      child: _CurrentTermProgressCard(term: calendar.current),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: _TermIcsExportBar(
                        calendar: calendar,
                        learnActions: learnActions,
                        savePathPicker: savePathPicker,
                      ),
                    ),
                  ],
                )
              else ...[
                _CurrentTermProgressCard(term: calendar.current),
                const SizedBox(height: 8),
                _TermIcsExportBar(
                  calendar: calendar,
                  learnActions: learnActions,
                  savePathPicker: savePathPicker,
                ),
              ],
              const SizedBox(height: 10),
              if (showTwoColumnTerms && upcoming.length == 1) ...[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _TermCard(
                        term: calendar.current,
                        heading: '当前学期',
                        highlight: true,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: upcomingCards.first),
                  ],
                ),
              ] else ...[
                _TermCard(
                  term: calendar.current,
                  heading: '当前学期',
                  highlight: true,
                ),
                const SizedBox(height: 12),
                Text('后续学期', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                if (upcoming.isEmpty)
                  const Text('网络学堂当前未提供后续学期时间')
                else if (showTwoColumnTerms)
                  _buildTermGrid(upcomingCards)
                else
                  for (final card in upcomingCards) ...[
                    card,
                    const SizedBox(height: 8),
                  ],
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _buildTermGrid(List<Widget> cards) {
    final rows = <Widget>[];
    for (var i = 0; i < cards.length; i += 2) {
      final hasSecond = i + 1 < cards.length;
      rows.add(
        Padding(
          padding: EdgeInsets.only(bottom: i + 2 < cards.length ? 8 : 0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: cards[i]),
              const SizedBox(width: 10),
              Expanded(child: hasSecond ? cards[i + 1] : const SizedBox.shrink()),
            ],
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: rows,
    );
  }
}

class _CurrentTermProgressCard extends StatelessWidget {
  const _CurrentTermProgressCard({required this.term});

  final calendar_sdk.AcademicTerm term;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final now = campusWallTime(DateTime.now());
    final today = DateTime(now.year, now.month, now.day);
    final start = DateTime.tryParse(term.startsOn);
    final end = DateTime.tryParse(term.endsOn);
    final firstDay = DateTime.tryParse(term.teachingWeekOne) ?? start;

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

    final tokens = ThudoThemeExtension.of(context);
    final isEnded = end != null && today.isAfter(end);
    final isUpcoming = start != null && today.isBefore(start);
    final statusTone = isEnded
        ? ThudoStatusTone.success
        : isUpcoming
        ? ThudoStatusTone.info
        : ThudoStatusTone.primary;

    return ThudoSurface(
      key: const ValueKey<String>('learn-term-progress-card'),
      leadingAccentColor: isEnded ? tokens.success : scheme.primary,
      padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          ThudoProgressRing(
            value: progress,
            size: 46,
            strokeWidth: 5,
            activeColor: isEnded ? tokens.success : scheme.primary,
            centerText: '$percent%',
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.timeline_rounded,
                      size: 15,
                      color: scheme.primary,
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        '当前学期进度',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 6,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    ThudoStatusPill(
                      label: weekLabel,
                      tone: statusTone,
                      compact: true,
                    ),
                    ThudoStatusPill(
                      label: remainingLabel,
                      tone: ThudoStatusTone.neutral,
                      icon: Icons.schedule_outlined,
                      compact: true,
                    ),
                  ],
                ),
              ],
            ),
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

  final calendar_sdk.AcademicTerm term;
  final String heading;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final accentColor = highlight ? scheme.primary : tokens.info;
    final start =
        DateTime.tryParse(term.startsOn) ?? DateTime.tryParse(term.teachingWeekOne);
    final topLabel = start != null ? '${start.month}月' : '学期';
    final dayText = start != null ? '${start.day}' : '--';
    final bottomLabel = start != null ? '${start.year}' : null;

    return ThudoSurface(
      leadingAccentColor: accentColor,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ThudoTearOffDateBadge(
            topLabel: topLabel,
            dayText: dayText,
            bottomLabel: bottomLabel,
            accentColor: accentColor,
            width: 44,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        heading,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: highlight
                              ? FontWeight.w700
                              : FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    ThudoStatusPill(
                      label: highlight ? '进行中' : '后续',
                      tone: highlight
                          ? ThudoStatusTone.primary
                          : ThudoStatusTone.info,
                      compact: true,
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 5,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (heading != term.label)
                      ThudoStatusPill(
                        label: term.label,
                        tone: ThudoStatusTone.primary,
                        compact: true,
                      ),
                    ThudoStatusPill(
                      label: '${term.startsOn} ~ ${term.endsOn}',
                      tone: ThudoStatusTone.neutral,
                      compact: true,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '学期日期：${term.startsOn} 至 ${term.endsOn}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurface,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '教学周起点：${term.teachingWeekOne} · 共 ${term.weekCount} 周',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TermIcsExportBar extends StatefulWidget {
  const _TermIcsExportBar({
    required this.calendar,
    this.learnActions,
    this.savePathPicker,
  });

  final calendar_sdk.LearnTermCalendar calendar;
  final ThuKitLearnActions? learnActions;
  final Future<String?> Function(String suggestedName)? savePathPicker;

  @override
  State<_TermIcsExportBar> createState() => _TermIcsExportBarState();
}

enum _IcsAction { exportFile, copyClipboard }

class _TermIcsExportBarState extends State<_TermIcsExportBar> {
  _IcsAction? _activeAction;
  String? _statusMessage;
  bool _isError = false;

  bool get _busy => _activeAction != null;

  Future<ThuKitLearnActions?> _resolveActions() async {
    if (widget.learnActions != null) return widget.learnActions;
    if (!mounted) return null;
    try {
      final container = ProviderScope.containerOf(context, listen: false);
      return await container.read(thuKitLearnActionsProvider.future);
    } on Object {
      return null;
    }
  }

  List<sdk.LearnIcsEventInput> _buildEvents() {
    final terms = <calendar_sdk.AcademicTerm>[
      widget.calendar.current,
      ...widget.calendar.upcoming,
    ];
    return terms
        .map((term) {
          final startIso = term.startsOn.contains('T')
              ? term.startsOn
              : '${term.startsOn}T00:00:00+08:00';
          final endIso = term.endsOn.isEmpty
              ? null
              : (term.endsOn.contains('T')
                    ? term.endsOn
                    : '${term.endsOn}T23:59:59+08:00');
          return sdk.LearnIcsEventInput(
            uid: 'thudo-learn-term-${term.startsOn}-${term.endsOn}',
            summary: '${term.label}（共 ${term.weekCount} 周）',
            startIso: startIso,
            endIso: endIso,
            description:
                '学期：${term.label}；教学周起点：${term.teachingWeekOne}；共 ${term.weekCount} 周',
          );
        })
        .toList(growable: false);
  }

  Future<String?> _generateIcs() async {
    final actions = await _resolveActions();
    if (actions == null) {
      if (mounted) {
        setState(() {
          _statusMessage = '当前会话未启用 .ics 日历导出';
          _isError = true;
        });
      }
      return null;
    }
    return actions.buildIcsCalendar(
      calendarName: '清华大学网络学堂学期日历',
      events: _buildEvents(),
    );
  }

  Future<void> _exportToFile() async {
    if (_busy) return;
    setState(() {
      _activeAction = _IcsAction.exportFile;
      _statusMessage = null;
      _isError = false;
    });
    try {
      final ics = await _generateIcs();
      if (!mounted || ics == null) return;
      final termTag = widget.calendar.current.startsOn
          .replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
      final suggestedName = 'learn_term_calendar_$termTag.ics';
      final savePath = widget.savePathPicker != null
          ? await widget.savePathPicker!(suggestedName)
          : (await getSaveLocation(suggestedName: suggestedName))?.path;
      if (!mounted) return;
      if (savePath == null || savePath.trim().isEmpty) {
        setState(() => _activeAction = null);
        return;
      }
      await File(savePath).writeAsString(ics);
      if (!mounted) return;
      setState(() {
        _activeAction = null;
        _statusMessage = '已导出 .ics：$savePath';
        _isError = false;
      });
      showThudoToast(context, '已导出 .ics 日历文件');
    } on Object catch (error) {
      if (!mounted) return;
      final msg = learnFailureMessage(error);
      setState(() {
        _activeAction = null;
        _statusMessage = msg;
        _isError = true;
      });
      showThudoToast(context, msg, isError: true);
    } finally {
      if (mounted && _activeAction == _IcsAction.exportFile) {
        setState(() => _activeAction = null);
      }
    }
  }

  Future<void> _copyToClipboard() async {
    if (_busy) return;
    setState(() {
      _activeAction = _IcsAction.copyClipboard;
      _statusMessage = null;
      _isError = false;
    });
    try {
      final ics = await _generateIcs();
      if (!mounted || ics == null) return;
      await Clipboard.setData(ClipboardData(text: ics));
      if (!mounted) return;
      setState(() {
        _activeAction = null;
        _statusMessage = '已复制 .ics 日历内容到剪贴板';
        _isError = false;
      });
      showThudoToast(context, '已复制 .ics 日历内容');
    } on Object catch (error) {
      if (!mounted) return;
      final msg = learnFailureMessage(error);
      setState(() {
        _activeAction = null;
        _statusMessage = msg;
        _isError = true;
      });
      showThudoToast(context, msg, isError: true);
    } finally {
      if (mounted && _activeAction == _IcsAction.copyClipboard) {
        setState(() => _activeAction = null);
      }
    }
  }

  Widget _foruiButton(
    BuildContext context, {
    required Key key,
    required FButtonVariant variant,
    required VoidCallback? onPress,
    required Widget prefix,
    required Widget child,
  }) {
    final button = FButton(
      key: key,
      variant: variant,
      size: FButtonSizeVariant.sm,
      mainAxisSize: MainAxisSize.min,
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final termCount = 1 + widget.calendar.upcoming.length;
    return ThudoSurface(
      key: const ValueKey<String>('learn-calendar-ics-export-bar'),
      leadingAccentColor: _isError ? tokens.danger : scheme.primary,
      leadingAccentWidth: 2.5,
      padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.calendar_month_outlined, size: 16, color: scheme.primary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '日历导出',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ThudoStatusPill(
                label: '$termCount 个学期',
                tone: ThudoStatusTone.primary,
                compact: true,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.end,
              children: [
                _foruiButton(
                  context,
                  key: const ValueKey<String>(
                    'learn-calendar-export-ics-button',
                  ),
                  variant: FButtonVariant.secondary,
                  onPress: _busy ? null : _exportToFile,
                  prefix: _activeAction == _IcsAction.exportFile
                      ? const ThudoActivityIndicator(size: 14)
                      : const Icon(Icons.download_outlined, size: 15),
                  child: const Text('导出 .ics'),
                ),
                _foruiButton(
                  context,
                  key: const ValueKey<String>(
                    'learn-calendar-copy-ics-button',
                  ),
                  variant: FButtonVariant.outline,
                  onPress: _busy ? null : _copyToClipboard,
                  prefix: _activeAction == _IcsAction.copyClipboard
                      ? const ThudoActivityIndicator(size: 14)
                      : const Icon(Icons.copy_outlined, size: 15),
                  child: const Text('复制 .ics'),
                ),
              ],
            ),
          ),
          if (_statusMessage != null) ...[
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                ThudoStatusPill(
                  icon: _isError
                      ? Icons.error_outline_rounded
                      : Icons.check_circle_outline_rounded,
                  label: _isError ? '导出失败' : '已完成',
                  tone: _isError
                      ? ThudoStatusTone.danger
                      : ThudoStatusTone.success,
                  compact: true,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _statusMessage!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: _isError ? tokens.danger : scheme.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
