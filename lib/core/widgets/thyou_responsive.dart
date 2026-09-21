import 'package:flutter/material.dart';

import '../design_system/thyou_breakpoints.dart';

class ThyouResponsive extends StatelessWidget {
  const ThyouResponsive({
    super.key,
    required this.compact,
    this.medium,
    this.expanded,
  });

  final WidgetBuilder compact;
  final WidgetBuilder? medium;
  final WidgetBuilder? expanded;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        final builder = switch (ThyouBreakpoints.fromWidth(width)) {
          ThyouWindowSize.compact => compact,
          ThyouWindowSize.medium => medium ?? compact,
          ThyouWindowSize.expanded => expanded ?? medium ?? compact,
        };
        return builder(context);
      },
    );
  }
}

class ThyouContent extends StatelessWidget {
  const ThyouContent({
    super.key,
    required this.child,
    this.maxWidth = ThyouBreakpoints.maxContentWidth,
    this.padding,
    this.alignment = Alignment.topCenter,
  });

  final Widget child;
  final double maxWidth;
  final EdgeInsetsGeometry? padding;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        return Padding(
          padding: padding ?? ThyouBreakpoints.pagePadding(width),
          child: Align(
            alignment: alignment,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth),
              child: child,
            ),
          ),
        );
      },
    );
  }
}
