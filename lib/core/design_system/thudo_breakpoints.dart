import 'package:material_ui/material_ui.dart';

enum ThudoWindowSize { compact, medium, expanded }

abstract final class ThudoBreakpoints {
  static const double compactMax = 599;
  static const double mediumMax = 839;
  static const double expandedMin = 840;
  static const double maxContentWidth = 1440;
  static const double wideContentWidth = 1600;

  static ThudoWindowSize fromWidth(double width) {
    if (width <= compactMax) {
      return ThudoWindowSize.compact;
    }
    if (width <= mediumMax) {
      return ThudoWindowSize.medium;
    }
    return ThudoWindowSize.expanded;
  }

  static bool isCompact(double width) =>
      fromWidth(width) == ThudoWindowSize.compact;

  static bool isExpanded(double width) =>
      fromWidth(width) == ThudoWindowSize.expanded;

  static EdgeInsets pagePadding(double width) {
    return switch (fromWidth(width)) {
      ThudoWindowSize.compact => const EdgeInsets.symmetric(
        horizontal: 16,
        vertical: 16,
      ),
      ThudoWindowSize.medium => const EdgeInsets.symmetric(
        horizontal: 20,
        vertical: 20,
      ),
      ThudoWindowSize.expanded => const EdgeInsets.symmetric(
        horizontal: 24,
        vertical: 20,
      ),
    };
  }
}

extension ThudoResponsiveContext on BuildContext {
  double get thudoWidth => MediaQuery.sizeOf(this).width;

  ThudoWindowSize get thudoWindowSize => ThudoBreakpoints.fromWidth(thudoWidth);

  bool get isThudoCompact => thudoWindowSize == ThudoWindowSize.compact;

  bool get isThudoExpanded => thudoWindowSize == ThudoWindowSize.expanded;
}
