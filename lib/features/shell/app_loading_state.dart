import 'package:flutter/material.dart';

import '../../core/core.dart';

class ThyouLoadingState extends StatelessWidget {
  const ThyouLoadingState({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = ThyouThemeExtension.of(context);

    return Scaffold(
      backgroundColor: colors.canvas,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(ThyouSpacing.lg),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: ThyouSurface(
                padding: const EdgeInsets.all(ThyouSpacing.xxl),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 36,
                      height: 36,
                      child: CircularProgressIndicator(
                        strokeWidth: 3,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                    const SizedBox(height: ThyouSpacing.lg),
                    Text('正在加载', style: theme.textTheme.titleMedium),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
