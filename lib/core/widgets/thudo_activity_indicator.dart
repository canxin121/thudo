import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

/// Compact loading indicator backed by Forui's [FCircularProgress] when an
/// [FTheme] is in scope, with a semantic label for screen readers.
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
    final hasForui = context.findAncestorWidgetOfExactType<FTheme>() != null;
    if (hasForui) {
      final variant = size <= 16
          ? FCircularProgressSizeVariant.sm
          : size >= 28
          ? FCircularProgressSizeVariant.lg
          : FCircularProgressSizeVariant.md;
      return SizedBox.square(
        dimension: size,
        child: Center(
          child: FCircularProgress(size: variant, semanticsLabel: label),
        ),
      );
    }
    return SizedBox.square(
      dimension: size,
      child: CircularProgressIndicator(strokeWidth: 2, semanticsLabel: label),
    );
  }
}
