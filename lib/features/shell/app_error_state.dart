import 'package:material_ui/material_ui.dart';
import 'package:forui/forui.dart';

import '../../core/core.dart';

class ThudoErrorState extends StatelessWidget {
  const ThudoErrorState({super.key, required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = ThudoThemeExtension.of(context);

    return thudoEnsureForuiTheme(
      context,
      FScaffold(
        childPad: false,
        child: Material(
          type: MaterialType.transparency,
          child: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 600;
            final horizontalPadding = compact
                ? ThudoSpacing.lg
                : ThudoSpacing.xxxl;
            final verticalPadding = compact
                ? ThudoSpacing.lg
                : ThudoSpacing.xxl;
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
                    child: ThudoSurface(
                      padding: EdgeInsets.symmetric(
                        horizontal: compact ? ThudoSpacing.lg : ThudoSpacing.xl,
                        vertical: compact ? ThudoSpacing.xl : ThudoSpacing.xxl,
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
                          const SizedBox(height: ThudoSpacing.lg),
                          Text(
                            '加载失败',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.headlineSmall,
                          ),
                          const SizedBox(height: ThudoSpacing.xs),
                          Text(
                            '暂时无法加载概览',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: ThudoSpacing.xl),
                          Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minWidth: 120),
                              child: FButton(
                                onPress: onRetry,
                                size: .lg,
                                mainAxisSize: MainAxisSize.min,
                                prefix: const Icon(Icons.refresh_rounded),
                                child: const Text('重新加载'),
                              ),
                            ),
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
        ),
      ),
    );
  }
}
