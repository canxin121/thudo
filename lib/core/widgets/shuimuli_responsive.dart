import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../design_system/shuimuli_breakpoints.dart';

class ShuimuliResponsive extends StatelessWidget {
  const ShuimuliResponsive({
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
        final builder = switch (ShuimuliBreakpoints.fromWidth(width)) {
          ShuimuliWindowSize.compact => compact,
          ShuimuliWindowSize.medium => medium ?? compact,
          ShuimuliWindowSize.expanded => expanded ?? medium ?? compact,
        };
        return builder(context);
      },
    );
  }
}

class ShuimuliContent extends StatelessWidget {
  const ShuimuliContent({
    super.key,
    required this.child,
    this.maxWidth = ShuimuliBreakpoints.maxContentWidth,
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
          padding: padding ?? ShuimuliBreakpoints.pagePadding(width),
          child: Align(
            alignment: alignment,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth),
              child: SizedBox(width: double.infinity, child: child),
            ),
          ),
        );
      },
    );
  }
}

/// Equal-width cards using the space their parent actually gives them.
/// Keep children under one parent when the column count changes so an already
/// loaded card retains its state. Round down widths to avoid a floating-point
/// overflow pushing the last card of a row onto a separate line.
class ShuimuliCardGrid extends StatelessWidget {
  const ShuimuliCardGrid({
    super.key,
    required this.children,
    this.minCardWidth = 240,
    this.minColumns = 1,
    this.maxColumns = 4,
    this.gap = 16,
    this.equalHeights = false,
  });

  final List<Widget> children;
  final double minCardWidth;
  final int minColumns;
  final int maxColumns;
  final double gap;
  final bool equalHeights;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      if (children.isEmpty) return const SizedBox.shrink();
      final columns = ((constraints.maxWidth + gap) / (minCardWidth + gap))
          .floor()
          .clamp(minColumns, maxColumns)
          .clamp(1, children.length);
      if (equalHeights) {
        return _UniformCardGrid(
          columns: columns,
          gap: gap,
          textDirection: Directionality.of(context),
          children: children,
        );
      }
      final width = columns == 1
          ? constraints.maxWidth
          : ((constraints.maxWidth - gap * (columns - 1)) / columns)
                .floorToDouble();
      return SizedBox(
        width: double.infinity,
        child: Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final child in children)
              SizedBox(
                key: child.key == null ? null : ValueKey(child.key),
                width: width,
                child: child,
              ),
          ],
        ),
      );
    },
  );
}

/// Measure real content first, then give every card the tallest measured
/// height. Children stay under one element when columns change, so resizing
/// cannot remount a loaded service preview. Normal layout also supports cards
/// containing LayoutBuilder, which cannot be measured using IntrinsicHeight.
class _UniformCardGrid extends MultiChildRenderObjectWidget {
  const _UniformCardGrid({
    required this.columns,
    required this.gap,
    required this.textDirection,
    required super.children,
  });

  final int columns;
  final double gap;
  final TextDirection textDirection;

  @override
  _RenderUniformCardGrid createRenderObject(BuildContext context) =>
      _RenderUniformCardGrid(columns, gap, textDirection);

  @override
  void updateRenderObject(BuildContext context, _RenderUniformCardGrid object) {
    object.configure(columns, gap, textDirection);
  }
}

class _CardGridParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderUniformCardGrid extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _CardGridParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _CardGridParentData> {
  _RenderUniformCardGrid(this._columns, this._gap, this._textDirection);

  int _columns;
  double _gap;
  TextDirection _textDirection;

  void configure(int columns, double gap, TextDirection textDirection) {
    if (_columns == columns && _gap == gap && _textDirection == textDirection) {
      return;
    }
    _columns = columns;
    _gap = gap;
    _textDirection = textDirection;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _CardGridParentData) {
      child.parentData = _CardGridParentData();
    }
  }

  double _cardWidth(double width) =>
      math.max(0, (width - _gap * (_columns - 1)) / _columns);

  Size _gridSize(BoxConstraints constraints, double height) {
    final rows = (childCount / _columns).ceil();
    return constraints.constrain(
      Size(
        constraints.maxWidth,
        rows == 0 ? 0 : rows * height + (rows - 1) * _gap,
      ),
    );
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final childConstraints = BoxConstraints.tightFor(
      width: _cardWidth(constraints.maxWidth),
    );
    var height = 0.0;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      height = math.max(height, child.getDryLayout(childConstraints).height);
    }
    return _gridSize(constraints, height);
  }

  @override
  void performLayout() {
    assert(constraints.hasBoundedWidth);
    final width = _cardWidth(constraints.maxWidth);
    final natural = BoxConstraints.tightFor(width: width);
    var height = 0.0;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      child.layout(natural, parentUsesSize: true);
      height = math.max(height, child.size.height);
    }
    size = _gridSize(constraints, height);
    // Keep height unbounded so asynchronously loaded content can invalidate
    // this grid's layout. A tight height would make each card its own relayout
    // boundary and leave it stuck at its previous content height.
    final uniform = BoxConstraints(
      minWidth: width,
      maxWidth: width,
      minHeight: height,
    );
    var index = 0;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      child.layout(uniform, parentUsesSize: true);
      final column = index % _columns;
      final left = column * (width + _gap);
      (child.parentData! as _CardGridParentData).offset = Offset(
        _textDirection == TextDirection.ltr ? left : size.width - width - left,
        (index ~/ _columns) * (height + _gap),
      );
      index++;
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}
