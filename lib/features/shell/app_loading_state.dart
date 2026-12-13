import 'package:material_ui/material_ui.dart';
import 'package:forui/forui.dart';

import '../../core/core.dart';

class ThudoLoadingState extends StatelessWidget {
  const ThudoLoadingState({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return thudoEnsureForuiTheme(
      context,
      FScaffold(
        childPad: false,
        child: Material(
          type: MaterialType.transparency,
          child: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(ThudoSpacing.lg),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: ThudoSurface(
                padding: const EdgeInsets.all(ThudoSpacing.xxl),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const ThudoActivityIndicator(
                      size: 36,
                      label: '正在加载',
                    ),
                    const SizedBox(height: ThudoSpacing.lg),
                    Text('正在加载', style: theme.textTheme.titleMedium),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
        ),
      ),
    );
  }
}
