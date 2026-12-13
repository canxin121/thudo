import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';

import '../design_system/thudo_breakpoints.dart';

class ThudoResponsive extends StatelessWidget {
  const ThudoResponsive({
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
        final builder = switch (ThudoBreakpoints.fromWidth(width)) {
          ThudoWindowSize.compact => compact,
          ThudoWindowSize.medium => medium ?? compact,
          ThudoWindowSize.expanded => expanded ?? medium ?? compact,
        };
        return builder(context);
      },
    );
  }
}

class ThudoContent extends StatelessWidget {
  const ThudoContent({
    super.key,
    required this.child,
    this.maxWidth = ThudoBreakpoints.maxContentWidth,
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
          padding: padding ?? ThudoBreakpoints.pagePadding(width),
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
class ThudoCardGrid extends StatelessWidget {
  const ThudoCardGrid({
    super.key,
    required this.children,
    this.minCardWidth = 240,
    this.minColumns = 1,
    this.maxColumns = 4,
    this.gap = 16,
    this.runGap,
    this.equalHeights = true,
    this.perRowHeights = false,
  });

  final List<Widget> children;
  final double minCardWidth;
  final int minColumns;
  final int maxColumns;
  final double gap;
  final double? runGap;
  final bool equalHeights;
  final bool perRowHeights;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      if (children.isEmpty) return const SizedBox.shrink();
      final effectiveRunGap = runGap ?? gap;
      final columns = ((constraints.maxWidth + gap) / (minCardWidth + gap))
          .floor()
          .clamp(minColumns, maxColumns)
          .clamp(1, children.length);
      if (equalHeights) {
        return _UniformCardGrid(
          columns: columns,
          gap: gap,
          runGap: effectiveRunGap,
          perRowHeights: perRowHeights,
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
          runSpacing: effectiveRunGap,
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

/// Responsive grid that strictly enforces equal column widths (including on
/// incomplete trailing rows) and equal row heights without fixed aspect ratios.
///
/// By default each row stretches to its own tallest card (`perRowHeights: true`),
/// avoiding unnecessary blank space on shorter rows while keeping every card in
/// the same row aligned. Set `perRowHeights: false` to match the single tallest
/// card across the whole grid.
class ThudoUniformGrid extends StatelessWidget {
  const ThudoUniformGrid({
    super.key,
    required this.children,
    this.minCardWidth = 240,
    this.minColumns = 1,
    this.maxColumns = 4,
    this.gap = 16,
    this.runGap,
    this.perRowHeights = true,
  });

  final List<Widget> children;
  final double minCardWidth;
  final int minColumns;
  final int maxColumns;
  final double gap;
  final double? runGap;
  final bool perRowHeights;

  @override
  Widget build(BuildContext context) => ThudoCardGrid(
    minCardWidth: minCardWidth,
    minColumns: minColumns,
    maxColumns: maxColumns,
    gap: gap,
    runGap: runGap,
    equalHeights: true,
    perRowHeights: perRowHeights,
    children: children,
  );
}

/// Measure real content first, then give every card in a row (or the whole
/// grid) the tallest measured height. Children stay under one element when
/// columns change, so resizing cannot remount a loaded service preview. Normal
/// layout also supports cards containing LayoutBuilder, which cannot be
/// measured using IntrinsicHeight.
class _UniformCardGrid extends MultiChildRenderObjectWidget {
  const _UniformCardGrid({
    required this.columns,
    required this.gap,
    required this.runGap,
    required this.perRowHeights,
    required this.textDirection,
    required super.children,
  });

  final int columns;
  final double gap;
  final double runGap;
  final bool perRowHeights;
  final TextDirection textDirection;

  @override
  _RenderUniformCardGrid createRenderObject(BuildContext context) =>
      _RenderUniformCardGrid(columns, gap, runGap, perRowHeights, textDirection);

  @override
  void updateRenderObject(BuildContext context, _RenderUniformCardGrid object) {
    object.configure(columns, gap, runGap, perRowHeights, textDirection);
  }
}

class _CardGridParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderUniformCardGrid extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _CardGridParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _CardGridParentData> {
  _RenderUniformCardGrid(
    this._columns,
    this._gap,
    this._runGap,
    this._perRowHeights,
    this._textDirection,
  );

  int _columns;
  double _gap;
  double _runGap;
  bool _perRowHeights;
  TextDirection _textDirection;

  void configure(
    int columns,
    double gap,
    double runGap,
    bool perRowHeights,
    TextDirection textDirection,
  ) {
    if (_columns == columns &&
        _gap == gap &&
        _runGap == runGap &&
        _perRowHeights == perRowHeights &&
        _textDirection == textDirection) {
      return;
    }
    _columns = columns;
    _gap = gap;
    _runGap = runGap;
    _perRowHeights = perRowHeights;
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

  Size _gridSizeFromRows(BoxConstraints constraints, List<double> rowHeights) {
    if (rowHeights.isEmpty) {
      return constraints.constrain(Size(constraints.maxWidth, 0));
    }
    var totalHeight = 0.0;
    for (final h in rowHeights) {
      totalHeight += h;
    }
    totalHeight += (rowHeights.length - 1) * _runGap;
    return constraints.constrain(Size(constraints.maxWidth, totalHeight));
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final rows = (childCount / _columns).ceil();
    if (rows == 0) {
      return constraints.constrain(Size(constraints.maxWidth, 0));
    }
    final childConstraints = BoxConstraints.tightFor(
      width: _cardWidth(constraints.maxWidth),
    );
    final rowHeights = List<double>.filled(rows, 0);
    var globalMax = 0.0;
    var index = 0;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      final h = child.getDryLayout(childConstraints).height;
      final row = index ~/ _columns;
      if (h > rowHeights[row]) rowHeights[row] = h;
      if (h > globalMax) globalMax = h;
      index++;
    }
    if (!_perRowHeights) {
      for (var r = 0; r < rows; r++) {
        rowHeights[r] = globalMax;
      }
    }
    return _gridSizeFromRows(constraints, rowHeights);
  }

  @override
  void performLayout() {
    assert(constraints.hasBoundedWidth);
    final rows = (childCount / _columns).ceil();
    if (rows == 0) {
      size = constraints.constrain(Size(constraints.maxWidth, 0));
      return;
    }
    final width = _cardWidth(constraints.maxWidth);
    final natural = BoxConstraints.tightFor(width: width);
    final rowHeights = List<double>.filled(rows, 0);
    var globalMax = 0.0;
    var index = 0;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      child.layout(natural, parentUsesSize: true);
      final h = child.size.height;
      final row = index ~/ _columns;
      if (h > rowHeights[row]) rowHeights[row] = h;
      if (h > globalMax) globalMax = h;
      index++;
    }
    if (!_perRowHeights) {
      for (var r = 0; r < rows; r++) {
        rowHeights[r] = globalMax;
      }
    }
    size = _gridSizeFromRows(constraints, rowHeights);
    final rowOffsets = List<double>.filled(rows, 0);
    for (var r = 1; r < rows; r++) {
      rowOffsets[r] = rowOffsets[r - 1] + rowHeights[r - 1] + _runGap;
    }
    // Keep height unbounded so asynchronously loaded content can invalidate
    // this grid's layout. A tight height would make each card its own relayout
    // boundary and leave it stuck at its previous content height.
    index = 0;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      final row = index ~/ _columns;
      final column = index % _columns;
      final uniform = BoxConstraints(
        minWidth: width,
        maxWidth: width,
        minHeight: rowHeights[row],
      );
      child.layout(uniform, parentUsesSize: true);
      final left = column * (width + _gap);
      (child.parentData! as _CardGridParentData).offset = Offset(
        _textDirection == TextDirection.ltr ? left : size.width - width - left,
        rowOffsets[row],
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
