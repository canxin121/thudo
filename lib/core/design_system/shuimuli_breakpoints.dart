import 'package:flutter/material.dart';

import 'shuimuli_spacing.dart';

enum ShuimuliWindowSize { compact, medium, expanded }

abstract final class ShuimuliBreakpoints {
  static const double compactMax = 599;
  static const double mediumMax = 839;
  static const double expandedMin = 840;
  static const double maxContentWidth = 1280;

  static ShuimuliWindowSize fromWidth(double width) {
    if (width <= compactMax) {
      return ShuimuliWindowSize.compact;
    }
    if (width <= mediumMax) {
      return ShuimuliWindowSize.medium;
    }
    return ShuimuliWindowSize.expanded;
  }

  static bool isCompact(double width) =>
      fromWidth(width) == ShuimuliWindowSize.compact;

  static bool isExpanded(double width) =>
      fromWidth(width) == ShuimuliWindowSize.expanded;

  static EdgeInsets pagePadding(double width) {
    return switch (fromWidth(width)) {
      ShuimuliWindowSize.compact => ShuimuliSpacing.compactScreen,
      ShuimuliWindowSize.medium => ShuimuliSpacing.screen,
      ShuimuliWindowSize.expanded => const EdgeInsets.symmetric(
        horizontal: ShuimuliSpacing.xxl,
        vertical: ShuimuliSpacing.xl,
      ),
    };
  }
}

extension ShuimuliResponsiveContext on BuildContext {
  double get shuimuliWidth => MediaQuery.sizeOf(this).width;

  ShuimuliWindowSize get shuimuliWindowSize => ShuimuliBreakpoints.fromWidth(shuimuliWidth);

  bool get isShuimuliCompact => shuimuliWindowSize == ShuimuliWindowSize.compact;

  bool get isShuimuliExpanded => shuimuliWindowSize == ShuimuliWindowSize.expanded;
}
