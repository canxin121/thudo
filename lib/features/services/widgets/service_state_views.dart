import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';

import 'package:thudo/core/core.dart';
import '../../../state/campus_auth_controller.dart';

import 'service_card.dart';

/// Returns `true` when an error or session status message indicates that
/// per-service second-factor verification (分服务二次验证) is required.
bool requiresServiceSecondFactor(String message) {
  final normalized = message.trim().toLowerCase();
  if (normalized.isEmpty) return false;
  return normalized.contains('second_factor') ||
      normalized.contains('second factor') ||
      normalized.contains('requires_second_factor') ||
      normalized.contains('interaction_required') ||
      normalized.contains('二次验证') ||
      normalized.contains('二次认证') ||
      normalized.contains('双因素') ||
      normalized.contains('验证步骤') ||
      normalized.contains('额外验证');
}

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
    final tokens = ThudoThemeExtension.of(context);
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
    this.serviceTitle,
    this.onSecondFactorVerified,
    this.gateway,
  });

  final String title;
  final String message;
  final VoidCallback? onRetry;
  final String? serviceTitle;
  final VoidCallback? onSecondFactorVerified;
  final Object? gateway;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = ThudoThemeExtension.of(context);
    final needsSecondFactor =
        requiresServiceSecondFactor(title) ||
        requiresServiceSecondFactor(message);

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
                needsSecondFactor
                    ? Icons.verified_user_outlined
                    : Icons.refresh_rounded,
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
          if (needsSecondFactor || onRetry != null) ...[
            const SizedBox(height: 14),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                if (needsSecondFactor)
                  Consumer(
                    builder: (consumerContext, ref, _) => ThudoButton(
                      key: const ValueKey('service-second-factor-button'),
                      variant: FButtonVariant.primary,
                      size: FButtonSizeVariant.sm,
                      mainAxisSize: MainAxisSize.min,
                      onPress: () async {
                        try {
                          await ref.read(campusAuthProvider.future);
                        } on Object {
                          // Allow synchronizeFromRuntime to recover from startup error.
                        }
                        if (!consumerContext.mounted) return;
                        await ref
                            .read(campusAuthProvider.notifier)
                            .synchronizeFromRuntime(
                              respectCancelCooldown: false,
                            );
                        if (!consumerContext.mounted) return;
                        if (ref
                                .read(campusAuthProvider)
                                .value
                                ?.isAuthenticated ==
                            true) {
                          (onSecondFactorVerified ?? onRetry)?.call();
                        }
                      },
                      prefix: const Icon(Icons.verified_user_outlined, size: 16),
                      child: const Text('完成二次验证'),
                    ),
                  ),
                if (onRetry != null)
                  ThudoButton(
                    variant: FButtonVariant.ghost,
                    size: FButtonSizeVariant.sm,
                    mainAxisSize: MainAxisSize.min,
                    onPress: onRetry,
                    child: const Text('重试'),
                  ),
              ],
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
    return ThudoShimmerScope(
      child: ThudoCardGrid(
        gap: serviceCardGridGap,
        children: [
          for (var index = 0; index < (itemCount < 1 ? 1 : itemCount); index++)
            const ServiceCardSkeleton(),
        ],
      ),
    );
  }
}

class ServiceCardSkeleton extends StatelessWidget {
  const ServiceCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return ThudoSurface(
      padding: ThudoSpacing.card,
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
          SizedBox(height: ThudoSpacing.lg),
          ServiceSkeletonBox(width: 130, height: 18),
          SizedBox(height: ThudoSpacing.sm),
          ServiceSkeletonBox(width: 70, height: 14),
          SizedBox(height: ThudoSpacing.sm),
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
    return ThudoSkeletonBox(width: width, height: height, radius: radius);
  }
}

class ServiceDetailLoadingView extends StatelessWidget {
  const ServiceDetailLoadingView({super.key});

  @override
  Widget build(BuildContext context) {
    return ThudoShimmerScope(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ThudoSurface(
            padding: ThudoSpacing.card,
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ServiceSkeletonBox(width: 64, height: 64, radius: 18),
                SizedBox(width: ThudoSpacing.lg),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ServiceSkeletonBox(width: 160, height: 22),
                      SizedBox(height: ThudoSpacing.sm),
                      ServiceSkeletonBox(width: 220, height: 16),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: ThudoSpacing.lg),
          ThudoSurface(
            padding: ThudoSpacing.card,
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ServiceSkeletonBox(width: 100, height: 18),
                SizedBox(height: ThudoSpacing.lg),
                ServiceSkeletonBox(height: 16),
                SizedBox(height: ThudoSpacing.sm),
                ServiceSkeletonBox(width: 260, height: 16),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
