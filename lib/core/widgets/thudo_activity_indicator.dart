import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../design_system/thudo_motion.dart';

/// Compact loading indicator backed by Forui's [FCircularProgress] when an
/// [FTheme] is in scope, with a semantic label for screen readers.
///
/// Always isolated in a [RepaintBoundary] so spinner frames never dirty outer
/// layout/opacity layers, and automatically pauses to a static determinate
/// arc whenever [TickerMode] is disabled (e.g., occluded/background window)
/// or platform Reduce Motion is enabled.
class ThudoActivityIndicator extends StatelessWidget {
  const ThudoActivityIndicator({
    super.key,
    this.size = 20,
    this.label = '正在加载',
  });

  final double size;
  final String label;

  @override
  Widget build(BuildContext context) {
    final allowMotion =
        TickerMode.valuesOf(context).enabled &&
        !ThudoMotion.shouldReduceMotion(context);
    if (!allowMotion) {
      return RepaintBoundary(
        child: SizedBox.square(
          dimension: size,
          child: CircularProgressIndicator(
            value: 0.72,
            strokeWidth: 2,
            semanticsLabel: label,
          ),
        ),
      );
    }
    final hasForui = context.findAncestorWidgetOfExactType<FTheme>() != null;
    if (hasForui) {
      final variant = size <= 16
          ? FCircularProgressSizeVariant.sm
          : size >= 28
          ? FCircularProgressSizeVariant.lg
          : FCircularProgressSizeVariant.md;
      return RepaintBoundary(
        child: SizedBox.square(
          dimension: size,
          child: Center(
            child: FCircularProgress(size: variant, semanticsLabel: label),
          ),
        ),
      );
    }
    return RepaintBoundary(
      child: SizedBox.square(
        dimension: size,
        child: CircularProgressIndicator(strokeWidth: 2, semanticsLabel: label),
      ),
    );
  }
}
