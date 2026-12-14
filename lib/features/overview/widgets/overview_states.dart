import 'package:material_ui/material_ui.dart';
import 'package:forui/forui.dart';

import '../overview_theme.dart';

enum OverviewSectionStatus { loading, empty, error }

class OverviewInlineEmptyState extends StatelessWidget {
  const OverviewInlineEmptyState({
    super.key,
    required this.icon,
    required this.message,
    this.accentColor,
  });

  final IconData icon;
  final String message;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = accentColor ?? theme.colorScheme.primary;

    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 2),
      child: Center(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: isDark ? 0.14 : 0.09),
                shape: BoxShape.circle,
                border: Border.all(
                  color: accent.withValues(alpha: isDark ? 0.24 : 0.16),
                  width: 1,
                ),
              ),
              alignment: Alignment.center,
              child: Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: isDark ? 0.24 : 0.15),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Icon(icon, size: 12, color: accent),
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                message,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

OverviewSectionStatus? resolveOverviewSectionStatus({
  required bool isLoading,
  required bool isEmpty,
  required String? errorMessage,
}) {
  if (isLoading) {
    return OverviewSectionStatus.loading;
  }
  if (errorMessage != null) {
    return OverviewSectionStatus.error;
  }
  if (isEmpty) {
    return OverviewSectionStatus.empty;
  }
  return null;
}

class ThudoEmptyState extends StatelessWidget {
  const ThudoEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.compact = false,
  });

  final IconData icon;
  final String title;
  final String message;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: compact ? 20 : 30),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: compact ? 42 : 50,
            height: compact ? 42 : 50,
            decoration: BoxDecoration(
              color: ThudoColors.of(context).background,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Icon(
              icon,
              size: compact ? 20 : 24,
              color: ThudoColors.of(context).faint,
            ),
          ),
          const SizedBox(height: 12),
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(
            message,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }
}

class ThudoSkeletonBox extends StatelessWidget {
  const ThudoSkeletonBox({
    super.key,
    this.width,
    required this.height,
    this.radius = ThudoMetrics.smallRadius,
  });

  final double? width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: ThudoColors.of(context).skeleton,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}

class OverviewSectionStateView extends StatelessWidget {
  const OverviewSectionStateView({
    super.key,
    required this.status,
    required this.emptyIcon,
    required this.emptyTitle,
    required this.emptyMessage,
    this.errorTitle = '暂时无法显示',
    this.errorMessage = '请稍后再试',
    this.onRetry,
    this.compact = true,
    this.loadingRows = 2,
  });

  final OverviewSectionStatus status;
  final IconData emptyIcon;
  final String emptyTitle;
  final String emptyMessage;
  final String errorTitle;
  final String errorMessage;
  final VoidCallback? onRetry;
  final bool compact;
  final int loadingRows;

  @override
  Widget build(BuildContext context) {
    return switch (status) {
      OverviewSectionStatus.loading => Semantics(
        container: true,
        liveRegion: true,
        label: '正在加载',
        child: _OverviewSectionLoading(compact: compact, rows: loadingRows),
      ),
      OverviewSectionStatus.empty => Semantics(
        container: true,
        label: '$emptyTitle。$emptyMessage',
        child: ThudoEmptyState(
          icon: emptyIcon,
          title: emptyTitle,
          message: emptyMessage,
          compact: compact,
        ),
      ),
      OverviewSectionStatus.error => Semantics(
        container: true,
        liveRegion: true,
        label: '$errorTitle。${_resolvedErrorMessage(errorMessage)}',
        child: _OverviewSectionError(
          title: errorTitle,
          message: _resolvedErrorMessage(errorMessage),
          onRetry: onRetry,
          compact: compact,
        ),
      ),
    };
  }
}

String _resolvedErrorMessage(String message) {
  return message.trim().isEmpty ? '请稍后再试' : message;
}

class _OverviewSectionLoading extends StatelessWidget {
  const _OverviewSectionLoading({required this.compact, required this.rows});

  final bool compact;
  final int rows;

  @override
  Widget build(BuildContext context) {
    final rowCount = rows < 1 ? 1 : rows;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: compact ? 20 : 30),
      child: Column(
        children: [
          for (var index = 0; index < rowCount; index++) ...[
            const _OverviewLoadingRow(),
            if (index != rowCount - 1) const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}

class _OverviewLoadingRow extends StatelessWidget {
  const _OverviewLoadingRow();

  @override
  Widget build(BuildContext context) {
    return const Row(
      children: [
        ThudoSkeletonBox(width: 48, height: 16),
        SizedBox(width: 14),
        Expanded(child: ThudoSkeletonBox(height: 44)),
      ],
    );
  }
}

class _OverviewSectionError extends StatelessWidget {
  const _OverviewSectionError({
    required this.title,
    required this.message,
    required this.onRetry,
    required this.compact,
  });

  final String title;
  final String message;
  final VoidCallback? onRetry;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: compact ? 20 : 30),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: compact ? 42 : 50,
            height: compact ? 42 : 50,
            decoration: BoxDecoration(
              color: ThudoColors.of(context).danger.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Icon(
              Icons.refresh_rounded,
              size: compact ? 20 : 24,
              color: ThudoColors.of(context).danger,
            ),
          ),
          const SizedBox(height: 12),
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(
            message,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          if (onRetry != null) ...[
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: FButton(
                variant: .outline,
                size: .sm,
                mainAxisSize: .max,
                onPress: onRetry,
                child: const Text('重试'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class OverviewLoadingView extends StatelessWidget {
  const OverviewLoadingView({super.key});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow = constraints.maxWidth < 820;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ThudoSkeletonBox(width: 112, height: 36),
                      SizedBox(height: 12),
                      ThudoSkeletonBox(width: 220, height: 16),
                    ],
                  ),
                ),
                if (!narrow) ...[
                  const ThudoSkeletonBox(width: 42, height: 42, radius: 14),
                  const SizedBox(width: 10),
                  const ThudoSkeletonBox(width: 42, height: 42, radius: 14),
                ],
              ],
            ),
            const SizedBox(height: 28),
            if (narrow)
              const Column(
                children: [
                  _LoadingPanel(),
                  SizedBox(height: 16),
                  _LoadingPanel(),
                ],
              )
            else
              const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 7, child: _LoadingPanel()),
                  SizedBox(width: 18),
                  Expanded(flex: 5, child: _LoadingPanel()),
                ],
              ),
            const SizedBox(height: 28),
            const ThudoSkeletonBox(width: 116, height: 24),
            const SizedBox(height: 14),
            const Wrap(
              spacing: 14,
              runSpacing: 14,
              children: [
                _LoadingServiceCard(),
                _LoadingServiceCard(),
                _LoadingServiceCard(),
                _LoadingServiceCard(),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _LoadingPanel extends StatelessWidget {
  const _LoadingPanel();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 230,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: ThudoColors.of(context).surface,
        borderRadius: BorderRadius.circular(ThudoMetrics.cardRadius),
        border: Border.all(color: ThudoColors.of(context).border),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ThudoSkeletonBox(width: 112, height: 22),
          SizedBox(height: 25),
          ThudoSkeletonBox(height: 48),
          SizedBox(height: 12),
          ThudoSkeletonBox(height: 48),
          SizedBox(height: 12),
          ThudoSkeletonBox(width: 180, height: 48),
        ],
      ),
    );
  }
}

class _LoadingServiceCard extends StatelessWidget {
  const _LoadingServiceCard();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 220,
      child: Container(
        height: 116,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: ThudoColors.of(context).surface,
          borderRadius: BorderRadius.circular(ThudoMetrics.cardRadius),
          border: Border.all(color: ThudoColors.of(context).border),
        ),
        child: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            ThudoSkeletonBox(width: 34, height: 34, radius: 11),
            ThudoSkeletonBox(width: 112, height: 14),
          ],
        ),
      ),
    );
  }
}
