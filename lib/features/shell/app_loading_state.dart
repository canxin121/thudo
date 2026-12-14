import 'package:material_ui/material_ui.dart';
import 'package:forui/forui.dart';

import '../../core/core.dart';

class ThudoLoadingState extends StatelessWidget {
  const ThudoLoadingState({super.key});

  @override
  Widget build(BuildContext context) {
    return thudoEnsureForuiTheme(
      context,
      FScaffold(
        childPad: false,
        child: Material(
          type: MaterialType.transparency,
          child: SafeArea(
            child: Semantics(
              label: '正在加载',
              child: const ThudoAppShellSkeleton(),
            ),
          ),
        ),
      ),
    );
  }
}
