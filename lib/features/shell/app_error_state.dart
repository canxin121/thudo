import 'package:flutter/material.dart';
import 'package:forui/forui.dart';

import '../../core/core.dart';

class ShuimuliErrorState extends StatelessWidget {
  const ShuimuliErrorState({super.key, required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = ShuimuliThemeExtension.of(context);

    return Scaffold(
      backgroundColor: colors.canvas,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 600;
            final horizontalPadding = compact
                ? ShuimuliSpacing.lg
                : ShuimuliSpacing.xxxl;
            final verticalPadding = compact
                ? ShuimuliSpacing.lg
                : ShuimuliSpacing.xxl;
            final availableHeight = constraints.hasBoundedHeight
                ? constraints.maxHeight - verticalPadding * 2
                : 0.0;

            return SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: horizontalPadding,
                vertical: verticalPadding,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: availableHeight > 0 ? availableHeight : 0,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 500),
                    child: ShuimuliSurface(
                      padding: EdgeInsets.symmetric(
                        horizontal: compact ? ShuimuliSpacing.lg : ShuimuliSpacing.xl,
                        vertical: compact ? ShuimuliSpacing.xl : ShuimuliSpacing.xxl,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          DecoratedBox(
                            decoration: BoxDecoration(
                              color: colors.surfaceSubtle,
                              shape: BoxShape.circle,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Icon(
                                Icons.cloud_off_outlined,
                                color: theme.colorScheme.onSurfaceVariant,
                                size: 28,
                              ),
                            ),
                          ),
                          const SizedBox(height: ShuimuliSpacing.lg),
                          Text(
                            '加载失败',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.headlineSmall,
                          ),
                          const SizedBox(height: ShuimuliSpacing.xs),
                          Text(
                            '暂时无法加载概览',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: ShuimuliSpacing.xl),
                          FButton(
                            onPress: onRetry,
                            size: .lg,
                            mainAxisSize: compact
                                ? MainAxisSize.max
                                : MainAxisSize.min,
                            prefix: const Icon(Icons.refresh_rounded),
                            child: const Text('重新加载'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
