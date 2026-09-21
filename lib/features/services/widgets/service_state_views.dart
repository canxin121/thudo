import 'package:flutter/material.dart';
import 'package:forui/forui.dart';

import 'package:thyou/core/core.dart';

import 'service_card.dart';

class ServiceEmptyState extends StatelessWidget {
  const ServiceEmptyState({
    super.key,
    this.icon = Icons.widgets_outlined,
    this.title = '暂无服务',
    this.message = '服务会显示在这里',
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = ThyouThemeExtension.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: tokens.surfaceSunken,
              shape: BoxShape.circle,
            ),
            child: SizedBox.square(
              dimension: 52,
              child: Icon(
                icon,
                size: 25,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(title, style: theme.textTheme.titleMedium),
          const SizedBox(height: 6),
          Text(
            message,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class ServiceErrorState extends StatelessWidget {
  const ServiceErrorState({
    super.key,
    this.title = '暂时无法显示',
    this.message = '请稍后再试',
    this.onRetry,
  });

  final String title;
  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = ThyouThemeExtension.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: tokens.danger.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: SizedBox.square(
              dimension: 52,
              child: Icon(
                Icons.refresh_rounded,
                size: 25,
                color: tokens.danger,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(title, style: theme.textTheme.titleMedium),
          const SizedBox(height: 6),
          Text(
            message,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (onRetry != null) ...[
            const SizedBox(height: 14),
            FButton(
              variant: FButtonVariant.ghost,
              size: FButtonSizeVariant.sm,
              mainAxisSize: MainAxisSize.min,
              onPress: onRetry,
              child: const Text('重试'),
            ),
          ],
        ],
      ),
    );
  }
}

class ServiceLoadingView extends StatelessWidget {
  const ServiceLoadingView({super.key, this.itemCount = 6});

  final int itemCount;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = serviceGridColumnCount(constraints.maxWidth);
        final gap = serviceCardGridGap;
        final itemWidth =
            (constraints.maxWidth - gap * (columns - 1)) / columns;
        final count = itemCount < 1 ? 1 : itemCount;

        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (var index = 0; index < count; index++)
              SizedBox(width: itemWidth, child: const ServiceCardSkeleton()),
          ],
        );
      },
    );
  }
}

class ServiceCardSkeleton extends StatelessWidget {
  const ServiceCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return ThyouSurface(
      padding: ThyouSpacing.card,
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ServiceSkeletonBox(width: 44, height: 44, radius: 12),
              Spacer(),
              ServiceSkeletonBox(width: 58, height: 22, radius: 99),
            ],
          ),
          SizedBox(height: ThyouSpacing.lg),
          ServiceSkeletonBox(width: 130, height: 18),
          SizedBox(height: ThyouSpacing.sm),
          ServiceSkeletonBox(width: 70, height: 14),
          SizedBox(height: ThyouSpacing.sm),
          ServiceSkeletonBox(height: 14),
        ],
      ),
    );
  }
}

class ServiceSkeletonBox extends StatelessWidget {
  const ServiceSkeletonBox({
    super.key,
    this.width,
    required this.height,
    this.radius = 8,
  });

  final double? width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final tokens = ThyouThemeExtension.of(context);
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: tokens.surfaceSunken,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}

class ServiceDetailLoadingView extends StatelessWidget {
  const ServiceDetailLoadingView({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ThyouSurface(
          padding: ThyouSpacing.card,
          child: const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ServiceSkeletonBox(width: 64, height: 64, radius: 18),
              SizedBox(width: ThyouSpacing.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ServiceSkeletonBox(width: 160, height: 22),
                    SizedBox(height: ThyouSpacing.sm),
                    ServiceSkeletonBox(width: 220, height: 16),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: ThyouSpacing.lg),
        ThyouSurface(
          padding: ThyouSpacing.card,
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ServiceSkeletonBox(width: 100, height: 18),
              SizedBox(height: ThyouSpacing.lg),
              ServiceSkeletonBox(height: 16),
              SizedBox(height: ThyouSpacing.sm),
              ServiceSkeletonBox(width: 260, height: 16),
            ],
          ),
        ),
      ],
    );
  }
}
