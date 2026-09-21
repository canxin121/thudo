import 'package:flutter/material.dart';

import 'thyou_spacing.dart';

enum ThyouWindowSize { compact, medium, expanded }

abstract final class ThyouBreakpoints {
  static const double compactMax = 599;
  static const double mediumMax = 839;
  static const double expandedMin = 840;
  static const double maxContentWidth = 1280;

  static ThyouWindowSize fromWidth(double width) {
    if (width <= compactMax) {
      return ThyouWindowSize.compact;
    }
    if (width <= mediumMax) {
      return ThyouWindowSize.medium;
    }
    return ThyouWindowSize.expanded;
  }

  static bool isCompact(double width) =>
      fromWidth(width) == ThyouWindowSize.compact;

  static bool isExpanded(double width) =>
      fromWidth(width) == ThyouWindowSize.expanded;

  static EdgeInsets pagePadding(double width) {
    return switch (fromWidth(width)) {
      ThyouWindowSize.compact => ThyouSpacing.compactScreen,
      ThyouWindowSize.medium => ThyouSpacing.screen,
      ThyouWindowSize.expanded => const EdgeInsets.symmetric(
        horizontal: ThyouSpacing.xxl,
        vertical: ThyouSpacing.xl,
      ),
    };
  }
}

extension ThyouResponsiveContext on BuildContext {
  double get thyouWidth => MediaQuery.sizeOf(this).width;

  ThyouWindowSize get thyouWindowSize => ThyouBreakpoints.fromWidth(thyouWidth);

  bool get isThyouCompact => thyouWindowSize == ThyouWindowSize.compact;

  bool get isThyouExpanded => thyouWindowSize == ThyouWindowSize.expanded;
}
