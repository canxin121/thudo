import 'package:flutter/rendering.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../design_system/thudo_motion.dart';
import '../design_system/thudo_spacing.dart';
import '../design_system/thudo_theme_extension.dart';
import 'thudo_activity_indicator.dart';
import 'thudo_visual_primitives.dart' show ThudoPulseDot;

bool hasForuiTheme(BuildContext context) =>
    context.findAncestorWidgetOfExactType<FTheme>() != null;

/// Shows a sleek Forui toast when an [FToaster] is in scope (the real app),
/// falling back to [ScaffoldMessenger] only in minimal standalone widget tests.
void showThudoToast(
  BuildContext context,
  String title, {
  String? description,
  bool isError = false,
  Duration duration = const Duration(seconds: 4),
}) {
  if (!context.mounted) {
    return;
  }
  final hasToaster =
      context.findAncestorStateOfType<FToasterState>() != null &&
      hasForuiTheme(context);
  if (hasToaster) {
    showFToast(
      context: context,
      title: Text(title),
      description: description == null ? null : Text(description),
      variant: isError ? FToastVariant.destructive : FToastVariant.primary,
      duration: duration,
    );
    return;
  }
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null || Scaffold.maybeOf(context) == null) {
    return;
  }
  final text = description == null ? title : '$title：$description';
  messenger.showSnackBar(
    SnackBar(content: Text(text), duration: duration),
  );
}

/// Forui-styled hairline divider with safe fallback when [FTheme] is absent.
class ThudoDivider extends StatelessWidget {
  const ThudoDivider({super.key, this.axis = Axis.horizontal});

  final Axis axis;

  @override
  Widget build(BuildContext context) {
    if (hasForuiTheme(context)) {
      return FDivider(axis: axis);
    }
    return axis == Axis.horizontal
        ? const Divider(height: 1)
        : const VerticalDivider(width: 1);
  }
}

/// Forui-styled pill button replacing Material [ChoiceChip] / [FilterChip]
/// with crisp contrast in both light and dark modes.
class ThudoFilterPill extends StatelessWidget {
  const ThudoFilterPill({
    super.key,
    required this.label,
    required this.selected,
    this.onPressed,
    this.icon,
    this.leading,
    this.expand = false,
  });

  final String label;
  final bool selected;
  final VoidCallback? onPressed;
  final IconData? icon;
  final Widget? leading;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final prefix = leading ?? (icon != null ? Icon(icon, size: 15) : null);
    final labelWidget = Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.center,
    );
    if (hasForuiTheme(context)) {
      return FButton(
        variant: selected ? FButtonVariant.primary : FButtonVariant.outline,
        size: FButtonSizeVariant.sm,
        mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
        prefix: prefix,
        onPress: onPressed,
        child: expand ? Flexible(child: labelWidget) : labelWidget,
      );
    }
    final chip = ChoiceChip(
      label: expand ? Center(heightFactor: 1, child: labelWidget) : labelWidget,
      avatar: prefix,
      selected: selected,
      onSelected: onPressed == null ? null : (_) => onPressed!(),
    );
    return expand ? SizedBox(width: double.infinity, child: chip) : chip;
  }
}

/// Renders interactive controls (buttons, filter pills, dropdowns, tabs)
/// stretched to fill 100% of the available width with equal column widths.
///
/// - 1 child: fills 100% of the row width.
/// - Multiple children on one row: equal-width [Expanded] slots filling 100%.
/// - When available width cannot fit all children at [minItemWidth] or exceeds
///   [maxColumns], splits into balanced full-width rows so every row fills
///   100% width with no right-side dead space.
class ThudoEqualRow extends StatelessWidget {
  const ThudoEqualRow({
    super.key,
    required this.children,
    this.spacing = ThudoSpacing.sm,
    this.runSpacing = ThudoSpacing.sm,
    this.minItemWidth = 0,
    this.maxColumns,
    this.crossAxisAlignment = CrossAxisAlignment.center,
  });

  final List<Widget> children;
  final double spacing;
  final double runSpacing;
  final double minItemWidth;
  final int? maxColumns;
  final CrossAxisAlignment crossAxisAlignment;

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) {
      return const SizedBox.shrink();
    }
    if (children.length == 1) {
      return SizedBox(width: double.infinity, child: children.first);
    }
    return _IntrinsicSafeLayout(
      fallbackWidth: minItemWidth > 0 ? minItemWidth : 240,
      child: LayoutBuilder(
        builder: (context, constraints) {
        final available = constraints.maxWidth;
        var cols = children.length;
        if (maxColumns != null && maxColumns! > 0 && cols > maxColumns!) {
          cols = maxColumns!;
        }
        if (minItemWidth > 0 && available.isFinite && available > 0) {
          final fit = ((available + spacing) / (minItemWidth + spacing))
              .floor()
              .clamp(1, cols);
          cols = fit;
        }
        final rowCount = (children.length / cols).ceil();
        final rows = <Widget>[];
        var index = 0;
        for (var r = 0; r < rowCount; r++) {
          final remainingItems = children.length - index;
          final remainingRows = rowCount - r;
          final count = (remainingItems / remainingRows).ceil();
          final rowChildren = children.sublist(index, index + count);
          index += count;
          rows.add(
            Row(
              crossAxisAlignment: crossAxisAlignment,
              children: [
                for (var i = 0; i < rowChildren.length; i++) ...[
                  if (i > 0) SizedBox(width: spacing),
                  Expanded(
                    child: SizedBox(
                      width: double.infinity,
                      child: rowChildren[i],
                    ),
                  ),
                ],
              ],
            ),
          );
        }
        if (rows.length == 1) {
          return rows.first;
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < rows.length; i++) ...[
              if (i > 0) SizedBox(height: runSpacing),
              rows[i],
            ],
          ],
        );
        },
      ),
    );
  }
}

class _IntrinsicSafeLayout extends SingleChildRenderObjectWidget {
  const _IntrinsicSafeLayout({
    required this.fallbackWidth,
    required super.child,
  });

  final double fallbackWidth;

  @override
  RenderObject createRenderObject(BuildContext context) {
    return _RenderIntrinsicSafeLayout(fallbackWidth: fallbackWidth);
  }

  @override
  void updateRenderObject(
    BuildContext context,
    covariant _RenderIntrinsicSafeLayout renderObject,
  ) {
    renderObject.fallbackWidth = fallbackWidth;
  }
}

class _RenderIntrinsicSafeLayout extends RenderProxyBox {
  _RenderIntrinsicSafeLayout({required this.fallbackWidth});

  double fallbackWidth;

  @override
  double computeMinIntrinsicWidth(double height) => fallbackWidth;

  @override
  double computeMaxIntrinsicWidth(double height) => fallbackWidth;

  @override
  double computeMinIntrinsicHeight(double width) => 36;

  @override
  double computeMaxIntrinsicHeight(double width) => 36;
}

/// Forui-first nested page shell replacing Material [Scaffold] + [AppBar].
/// Renders a hairline-separated [FHeader.nested] with automatic back action
/// and proper light/dark [FColors.background].
class ThudoPageScaffold extends StatelessWidget {
  const ThudoPageScaffold({
    super.key,
    required this.title,
    required this.child,
    this.actions = const [],
    this.leading,
    this.onBack,
    this.backButtonKey,
    this.footer,
    this.showBackButton = true,
    this.childPad = false,
    this.maxWidth,
  });

  final Widget title;
  final Widget child;
  final List<Widget> actions;
  final Widget? leading;
  final VoidCallback? onBack;
  final Key? backButtonKey;
  final Widget? footer;
  final bool showBackButton;
  final bool childPad;
  final double? maxWidth;

  @override
  Widget build(BuildContext context) {
    final canPop = showBackButton && Navigator.of(context).canPop();
    final hasBackAction = onBack != null || canPop;
    final hasLeading = leading != null || hasBackAction;
    final backCallback = onBack ?? () => Navigator.of(context).maybePop();
    final alignedChild = maxWidth == null
        ? child
        : Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth!),
              child: SizedBox(width: double.infinity, child: child),
            ),
          );
    if (hasForuiTheme(context)) {
      final colors = FTheme.of(context).colors;
      final prefixes = <Widget>[
        if (leading != null)
          SizedBox.square(
            dimension: ThudoHeaderMetrics.backButtonSize,
            child: Center(child: leading!),
          )
        else if (hasBackAction)
          SizedBox.square(
            dimension: ThudoHeaderMetrics.backButtonSize,
            child: Tooltip(
              message: '返回',
              child: FHeaderAction.back(
                key: backButtonKey,
                semanticsLabel: '返回',
                onPress: backCallback,
              ),
            ),
          ),
      ];
      final headerBar = FHeader.nested(
        style: const FHeaderStyleDelta.delta(
          padding: EdgeInsetsGeometryDelta.value(
            ThudoHeaderMetrics.headerPadding,
          ),
          actionStyle: FHeaderActionStyleDelta.delta(
            padding: EdgeInsetsGeometryDelta.value(
              EdgeInsets.all(ThudoHeaderMetrics.backButtonPadding),
            ),
          ),
        ),
        title: title,
        titleAlignment: Alignment.centerLeft,
        prefixes: prefixes,
        suffixes: actions,
      );
      return FScaffold(
        childPad: childPad,
        header: DecoratedBox(
          decoration: BoxDecoration(
            color: colors.background,
            border: Border(bottom: BorderSide(color: colors.border)),
          ),
          child: headerBar,
        ),
        footer: footer,
        child: Material(type: MaterialType.transparency, child: alignedChild),
      );
    }
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leadingWidth: hasLeading ? ThudoHeaderMetrics.materialLeadingWidth : 0,
        titleSpacing: hasLeading
            ? ThudoHeaderMetrics.titleSpacing
            : ThudoHeaderMetrics.titleLeadingInsetWithoutBack,
        leading: hasLeading
            ? Padding(
                padding: const EdgeInsets.only(
                  left: ThudoHeaderMetrics.horizontalPadding,
                ),
                child: SizedBox.square(
                  dimension: ThudoHeaderMetrics.backButtonSize,
                  child: leading != null
                      ? Center(child: leading!)
                      : IconButton(
                          key: backButtonKey,
                          padding: const EdgeInsets.all(
                            ThudoHeaderMetrics.backButtonPadding,
                          ),
                          constraints: const BoxConstraints.tightFor(
                            width: ThudoHeaderMetrics.backButtonSize,
                            height: ThudoHeaderMetrics.backButtonSize,
                          ),
                          iconSize: ThudoHeaderMetrics.backIconSize,
                          tooltip: '返回',
                          icon: const Icon(Icons.arrow_back),
                          onPressed: backCallback,
                        ),
                ),
              )
            : null,
        title: title,
        actions: actions,
      ),
      body: alignedChild,
      bottomNavigationBar: footer,
    );
  }
}

/// Centered Forui dialog wrapper replacing Material [AlertDialog].
/// Strictly centered (never a bottom sheet) and fully light/dark aware.
class ThudoDialog extends StatelessWidget {
  const ThudoDialog({
    super.key,
    this.title,
    this.subtitle,
    required this.body,
    this.actions = const [],
    this.constraints = const BoxConstraints(minWidth: 300, maxWidth: 520),
    this.animation,
  });

  final Widget? title;
  final Widget? subtitle;
  final Widget body;
  final List<Widget> actions;
  final BoxConstraints constraints;
  final Animation<double>? animation;

  @override
  Widget build(BuildContext context) {
    final effectiveAnimation =
        animation ?? _ThudoDialogAnimationScope.maybeOf(context);
    if (hasForuiTheme(context)) {
      return FDialog(
        animation: effectiveAnimation,
        constraints: constraints,
        builder: (context, style) {
          final colors = FTheme.of(context).colors;
          return Material(
            type: MaterialType.transparency,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (title != null)
                    DefaultTextStyle(
                      style: style.titleTextStyle.copyWith(
                        color: colors.foreground,
                      ),
                      child: title!,
                    ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 6),
                    DefaultTextStyle(
                      style: style.bodyTextStyle.copyWith(
                        color: colors.mutedForeground,
                      ),
                      child: subtitle!,
                    ),
                  ],
                  if (title != null || subtitle != null)
                    const SizedBox(height: ThudoSpacing.md),
                  Flexible(
                    child: DefaultTextStyle(
                      style: style.bodyTextStyle.copyWith(
                        color: colors.foreground,
                      ),
                      child: body,
                    ),
                  ),
                  if (actions.isNotEmpty) ...[
                    const SizedBox(height: ThudoSpacing.lg),
                    ThudoEqualRow(
                      spacing: 8,
                      runSpacing: 8,
                      minItemWidth: 110,
                      children: actions,
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      );
    }
    return thudoEnsureForuiTheme(
      context,
      AlertDialog(
        title: title,
        content: ConstrainedBox(constraints: constraints, child: body),
        actions: actions,
      ),
    );
  }
}

class _ThudoDialogAnimationScope extends InheritedWidget {
  const _ThudoDialogAnimationScope({
    required this.animation,
    required super.child,
  });

  final Animation<double> animation;

  static Animation<double>? maybeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<_ThudoDialogAnimationScope>()
        ?.animation;
  }

  @override
  bool updateShouldNotify(covariant _ThudoDialogAnimationScope oldWidget) =>
      oldWidget.animation != animation;
}

/// Shows a centered [ThudoDialog] via Forui's [showFDialog] when [FTheme] is
/// available, or [showDialog] otherwise.
Future<T?> showThudoDialog<T>({
  required BuildContext context,
  required Widget Function(BuildContext context) builder,
  bool barrierDismissible = true,
}) {
  if (hasForuiTheme(context)) {
    return showFDialog<T>(
      context: context,
      barrierDismissible: barrierDismissible,
      builder: (context, style, animation) {
        final built = builder(context);
        final scoped = _ThudoDialogAnimationScope(
          animation: animation,
          child: built,
        );
        if (built is ThudoDialog || built is FDialog) {
          return scoped;
        }
        if (ThudoMotion.shouldReduceMotion(context)) {
          return scoped;
        }
        final curved = CurvedAnimation(
          parent: animation,
          curve: ThudoMotion.standard,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.96, end: 1.0).animate(curved),
            child: scoped,
          ),
        );
      },
    );
  }
  return showDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    builder: builder,
  );
}

/// Inline Forui status banner replacing ad-hoc colored Material containers.
class ThudoAlertBanner extends StatelessWidget {
  const ThudoAlertBanner({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.destructive = false,
  });

  final Widget title;
  final Widget? subtitle;
  final Widget? icon;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    if (hasForuiTheme(context)) {
      return FAlert(
        variant: destructive ? FAlertVariant.destructive : FAlertVariant.primary,
        icon: icon,
        title: title,
        subtitle: subtitle,
      );
    }
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: destructive
            ? scheme.errorContainer
            : scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          title,
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            subtitle!,
          ],
        ],
      ),
    );
  }
}

/// Safe wrapper around [FButton] that automatically provides a brightness-matched
/// [FTheme] when rendered outside the app's root [FTheme] (e.g., standalone
/// Material-only widget tests), while rendering [FButton] directly in the app.
class ThudoButton extends StatelessWidget {
  const ThudoButton({
    super.key,
    required this.onPress,
    required this.child,
    this.variant = FButtonVariant.primary,
    this.size = FButtonSizeVariant.md,
    this.mainAxisSize = MainAxisSize.min,
    this.prefix,
    this.suffix,
    this.selected = false,
    this.autofocus = false,
    this.semanticsLabel,
    this.loading = false,
    this.loadingLabel,
  }) : _isIcon = false;

  const ThudoButton.icon({
    super.key,
    required this.onPress,
    required this.child,
    this.variant = FButtonVariant.outline,
    this.size = FButtonSizeVariant.md,
    this.selected = false,
    this.autofocus = false,
    this.semanticsLabel,
    this.loading = false,
    this.loadingLabel,
  }) : _isIcon = true,
       mainAxisSize = MainAxisSize.min,
       prefix = null,
       suffix = null;

  final VoidCallback? onPress;
  final Widget child;
  final FButtonVariant variant;
  final FButtonSizeVariant size;
  final MainAxisSize mainAxisSize;
  final Widget? prefix;
  final Widget? suffix;
  final bool selected;
  final bool autofocus;
  final String? semanticsLabel;
  final bool loading;
  final String? loadingLabel;
  final bool _isIcon;

  @override
  Widget build(BuildContext context) {
    final effectiveOnPress = loading ? null : onPress;
    final effectivePrefix = loading
        ? ThudoActivityIndicator(
            size: size == FButtonSizeVariant.sm ? 13 : 15,
            label: loadingLabel ?? semanticsLabel ?? '正在处理',
          )
        : prefix;
    final rawChild = loading && loadingLabel != null && !_isIcon
        ? Text(loadingLabel!)
        : child;
    final effectiveChild = !_isIcon && rawChild is! Flexible
        ? Flexible(child: rawChild)
        : rawChild;
    final iconContent = _isIcon
        ? AnimatedSwitcher(
            duration: ThudoMotion.durationOf(context, ThudoMotion.fast),
            switchInCurve: ThudoMotion.standard,
            child: loading
                ? KeyedSubtree(
                    key: const ValueKey('btn-loading'),
                    child: ThudoActivityIndicator(
                      size: size == FButtonSizeVariant.sm ? 14 : 16,
                      label: loadingLabel ?? semanticsLabel ?? '正在处理',
                    ),
                  )
                : KeyedSubtree(key: const ValueKey('btn-idle'), child: child),
          )
        : effectiveChild;
    final button = _isIcon
        ? FButton.icon(
            variant: variant,
            size: size,
            selected: selected,
            autofocus: autofocus,
            semanticsLabel: semanticsLabel,
            onPress: effectiveOnPress,
            child: iconContent,
          )
        : FButton(
            variant: variant,
            size: size,
            mainAxisSize: mainAxisSize,
            prefix: effectivePrefix == null
                ? null
                : AnimatedSwitcher(
                    duration: ThudoMotion.durationOf(context, ThudoMotion.fast),
                    child: KeyedSubtree(
                      key: ValueKey(loading ? 'prefix-loading' : 'prefix-idle'),
                      child: effectivePrefix,
                    ),
                  ),
            suffix: suffix,
            selected: selected,
            autofocus: autofocus,
            semanticsLabel: semanticsLabel,
            onPress: effectiveOnPress,
            child: mainAxisSize == MainAxisSize.max &&
                    effectiveChild is! Flexible
                ? Flexible(
                    child: DefaultTextStyle.merge(
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      child: effectiveChild,
                    ),
                  )
                : effectiveChild,
          );
    if (hasForuiTheme(context)) {
      return button;
    }
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return FTheme(
      data: isDark ? FTheme.neutral.dark.touch : FTheme.neutral.light.touch,
      child: button,
    );
  }
}

/// Wraps [child] in a brightness-matched [FTheme] only when no [FTheme]
/// ancestor exists (e.g., standalone Material-only widget tests).
Widget thudoEnsureForuiTheme(BuildContext context, Widget child) {
  if (hasForuiTheme(context)) {
    return child;
  }
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return FTheme(
    data: isDark ? FTheme.neutral.dark.touch : FTheme.neutral.light.touch,
    child: child,
  );
}

/// Forui-styled text input replacing Material [TextField] with crisp light/dark
/// borders, focus ring, and safe [FTheme] fallback.
class ThudoTextField extends StatelessWidget {
  const ThudoTextField({
    super.key,
    this.controller,
    this.label,
    this.hint,
    this.description,
    this.error,
    this.obscureText = false,
    this.enabled = true,
    this.autofocus = false,
    this.maxLines = 1,
    this.minLines,
    this.keyboardType,
    this.textInputAction,
    this.focusNode,
    this.onChanged,
    this.onSubmitted,
    this.prefixIcon,
    this.suffixIcon,
  });

  final TextEditingController? controller;
  final Widget? label;
  final String? hint;
  final Widget? description;
  final Widget? error;
  final bool obscureText;
  final bool enabled;
  final bool autofocus;
  final int? maxLines;
  final int? minLines;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final FocusNode? focusNode;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final Widget? prefixIcon;
  final Widget? suffixIcon;

  @override
  Widget build(BuildContext context) {
    final field = FTextField(
      control: FTextFieldControl.managed(
        controller: controller,
        onChange: onChanged == null ? null : (v) => onChanged!(v.text),
      ),
      label: label,
      hint: hint,
      description: description,
      error: error,
      obscureText: obscureText,
      enabled: enabled,
      autofocus: autofocus,
      maxLines: maxLines,
      minLines: minLines,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      focusNode: focusNode,
      onSubmit: onSubmitted,
      prefixBuilder: prefixIcon == null
          ? null
          : (_, _, _) => Padding(
              padding: const EdgeInsetsDirectional.only(start: 10),
              child: prefixIcon,
            ),
      suffixBuilder: suffixIcon == null
          ? null
          : (_, _, _) => Padding(
              padding: const EdgeInsetsDirectional.only(end: 6),
              child: suffixIcon,
            ),
    );
    return thudoEnsureForuiTheme(context, field);
  }
}

/// Forui ghost icon button replacing Material [IconButton] (removes circular
/// Material ink splash while preserving tooltips and semantics).
class ThudoIconButton extends StatelessWidget {
  const ThudoIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.variant = FButtonVariant.ghost,
    this.size = FButtonSizeVariant.sm,
    this.selected = false,
  });

  final Widget icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final FButtonVariant variant;
  final FButtonSizeVariant size;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final btn = ThudoButton.icon(
      variant: variant,
      size: size,
      selected: selected,
      semanticsLabel: tooltip,
      onPress: onPressed,
      child: icon,
    );
    if (tooltip == null || tooltip!.isEmpty) {
      return btn;
    }
    return Tooltip(message: tooltip!, child: btn);
  }
}

/// Forui tappable area replacing Material [InkWell] ink ripples with crisp
/// hover/press micro-interaction feedback.
class ThudoTappable extends StatefulWidget {
  const ThudoTappable({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.semanticsLabel,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final String? semanticsLabel;

  @override
  State<ThudoTappable> createState() => _ThudoTappableState();
}

class _ThudoTappableState extends State<ThudoTappable> {
  bool _hovered = false;
  bool _pressed = false;

  bool get _interactive => widget.onTap != null || widget.onLongPress != null;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final overlayColor = _pressed
        ? (isDark
            ? Colors.white.withValues(alpha: 0.07)
            : Colors.black.withValues(alpha: 0.05))
        : _hovered
        ? (isDark
            ? Colors.white.withValues(alpha: 0.035)
            : Colors.black.withValues(alpha: 0.025))
        : Colors.transparent;
    final fast = ThudoMotion.durationOf(context, ThudoMotion.fast);

    final body = AnimatedScale(
      scale: _pressed && _interactive ? 0.988 : 1.0,
      duration: ThudoMotion.durationOf(
        context,
        const Duration(milliseconds: 100),
      ),
      curve: ThudoMotion.standard,
      child: AnimatedContainer(
        duration: fast,
        curve: ThudoMotion.standard,
        foregroundDecoration: BoxDecoration(color: overlayColor),
        child: widget.child,
      ),
    );

    return thudoEnsureForuiTheme(
      context,
      MouseRegion(
        onEnter: _interactive ? (_) => setState(() => _hovered = true) : null,
        onExit: _interactive
            ? (_) => setState(() {
                _hovered = false;
                _pressed = false;
              })
            : null,
        child: Listener(
          onPointerDown: _interactive
              ? (_) => setState(() => _pressed = true)
              : null,
          onPointerUp: _interactive
              ? (_) => setState(() => _pressed = false)
              : null,
          onPointerCancel: _interactive
              ? (_) => setState(() => _pressed = false)
              : null,
          child: FTappable(
            semanticsLabel: widget.semanticsLabel,
            onPress: widget.onTap,
            onLongPress: widget.onLongPress,
            child: body,
          ),
        ),
      ),
    );
  }
}

/// Forui list tile replacing Material [ListTile] with crisp borders and
/// light/dark theme alignment.
class ThudoTile extends StatelessWidget {
  const ThudoTile({
    super.key,
    required this.title,
    this.subtitle,
    this.prefix,
    this.suffix,
    this.details,
    this.onTap,
    this.selected = false,
    this.enabled = true,
  });

  final Widget title;
  final Widget? subtitle;
  final Widget? prefix;
  final Widget? suffix;
  final Widget? details;
  final VoidCallback? onTap;
  final bool selected;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return thudoEnsureForuiTheme(
      context,
      FTile(
        title: title,
        subtitle: subtitle,
        prefix: prefix,
        suffix: suffix,
        details: details,
        selected: selected,
        enabled: enabled,
        onPress: onTap,
      ),
    );
  }
}


/// Option descriptor for [ThudoSelect].
class ThudoSelectOption<T> {
  const ThudoSelectOption({
    required this.value,
    required this.label,
    this.subtitle,
    this.prefix,
    this.enabled = true,
  });

  final T value;
  final String label;
  final String? subtitle;
  final Widget? prefix;
  final bool enabled;
}

/// Forui single-select dropdown replacing Material [DropdownButtonFormField].
class ThudoSelect<T> extends StatelessWidget {
  const ThudoSelect({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    this.label,
    this.hint,
    this.description,
    this.enabled = true,
    this.clearable = false,
  });

  final List<ThudoSelectOption<T>> options;
  final T? value;
  final ValueChanged<T?>? onChanged;
  final String? label;
  final String? hint;
  final String? description;
  final bool enabled;
  final bool clearable;

  String _formatValue(T v) {
    for (final opt in options) {
      if (opt.value == v) {
        return opt.label;
      }
    }
    return v.toString();
  }

  @override
  Widget build(BuildContext context) {
    final effectiveEnabled = enabled && onChanged != null;
    final hasValue = value != null && options.any((o) => o.value == value);
    return SizedBox(
      width: double.infinity,
      child: thudoEnsureForuiTheme(
        context,
        FSelect<T>.rich(
        control: FSelectControl<T>.lifted(
          value: hasValue ? value : null,
          onChange: (next) {
            if (effectiveEnabled) {
              onChanged?.call(next);
            }
          },
        ),
        format: _formatValue,
        label: label == null ? null : Text(label!),
        hint: hint,
        description: description == null ? null : Text(description!),
        enabled: effectiveEnabled,
        clearable: clearable,
        children: [
          for (final opt in options)
            FSelectItem<T>(
              title: Text(opt.label),
              subtitle: opt.subtitle == null ? null : Text(opt.subtitle!),
              prefix: opt.prefix,
              value: opt.value,
              enabled: opt.enabled,
            ),
        ],
      ),
      ),
    );
  }
}

/// Forui checkbox replacing Material [Checkbox].
class ThudoCheckbox extends StatelessWidget {
  const ThudoCheckbox({
    super.key,
    required this.value,
    required this.onChanged,
    this.label,
    this.description,
    this.enabled = true,
    this.semanticsLabel,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final Widget? label;
  final Widget? description;
  final bool enabled;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final effectiveEnabled = enabled && onChanged != null;
    return thudoEnsureForuiTheme(
      context,
      FCheckbox(
        value: value,
        onChange: effectiveEnabled ? onChanged : null,
        enabled: effectiveEnabled,
        label: label,
        description: description,
        semanticsLabel: semanticsLabel,
      ),
    );
  }
}

/// Menu action item for [ThudoPopoverMenu].
class ThudoMenuItem<T> {
  const ThudoMenuItem({
    required this.value,
    required this.label,
    this.icon,
    this.destructive = false,
    this.enabled = true,
  });

  final T value;
  final String label;
  final IconData? icon;
  final bool destructive;
  final bool enabled;
}

/// Forui popover menu replacing Material [PopupMenuButton].
class ThudoPopoverMenu<T> extends StatelessWidget {
  const ThudoPopoverMenu({
    super.key,
    required this.items,
    required this.onSelected,
    this.icon = Icons.more_vert_rounded,
    this.tooltip,
    this.triggerBuilder,
    this.menuAnchor = Alignment.topRight,
    this.childAnchor = Alignment.bottomRight,
  });

  final List<ThudoMenuItem<T>> items;
  final ValueChanged<T> onSelected;
  final IconData icon;
  final String? tooltip;
  final Widget Function(BuildContext context, VoidCallback toggle)?
      triggerBuilder;
  final AlignmentGeometry menuAnchor;
  final AlignmentGeometry childAnchor;

  @override
  Widget build(BuildContext context) {
    return thudoEnsureForuiTheme(
      context,
      FPopoverMenu(
        menuAnchor: menuAnchor,
        childAnchor: childAnchor,
        menuBuilder: (context, controller, _) => [
          FItemGroup(
            children: [
              for (final item in items)
                FItem(
                  variant: item.destructive
                      ? FItemVariant.destructive
                      : FItemVariant.primary,
                  enabled: item.enabled,
                  prefix: item.icon == null ? null : Icon(item.icon, size: 16),
                  title: Text(item.label),
                  onPress: item.enabled
                      ? () {
                          controller.hide();
                          onSelected(item.value);
                        }
                      : null,
                ),
            ],
          ),
        ],
        builder: (context, controller, _) {
          if (triggerBuilder != null) {
            return triggerBuilder!(context, controller.toggle);
          }
          return ThudoIconButton(
            icon: Icon(icon),
            tooltip: tooltip,
            onPressed: controller.toggle,
          );
        },
      ),
    );
  }
}

/// Tab descriptor for [ThudoTabs].
class ThudoTabItem {
  const ThudoTabItem({
    required this.label,
    required this.child,
    this.icon,
  });

  final String label;
  final Widget child;
  final IconData? icon;
}

/// Forui tabbed container replacing Material [TabBar] + [TabBarView].
class ThudoTabs extends StatelessWidget {
  const ThudoTabs({
    super.key,
    required this.tabs,
    this.index,
    this.initialIndex = 0,
    this.onChanged,
    this.scrollable = false,
    this.expands = false,
  });

  final List<ThudoTabItem> tabs;
  final int? index;
  final int initialIndex;
  final ValueChanged<int>? onChanged;
  final bool scrollable;
  final bool expands;

  @override
  Widget build(BuildContext context) {
    final control = index != null
        ? FTabControl.lifted(
            index: index!.clamp(0, tabs.length - 1),
            onChange: onChanged ?? (_) {},
          )
        : FTabControl.managed(
            initial: initialIndex.clamp(0, tabs.length - 1),
            onChange: onChanged,
          );
    return thudoEnsureForuiTheme(
      context,
      FTabs(
        control: control,
        scrollable: scrollable,
        expands: expands,
        children: [
          for (final tab in tabs)
            FTabEntry(
              label: tab.icon == null
                  ? Text(tab.label)
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(tab.icon, size: 15),
                        const SizedBox(width: 6),
                        Text(tab.label),
                      ],
                    ),
              child: tab.child,
            ),
        ],
      ),
    );
  }
}

/// Forui form text input replacing Material [TextFormField].
class ThudoTextFormField extends StatelessWidget {
  const ThudoTextFormField({
    super.key,
    this.controller,
    this.label,
    this.hint,
    this.description,
    this.obscureText = false,
    this.enabled = true,
    this.autofocus = false,
    this.keyboardType,
    this.textInputAction = TextInputAction.next,
    this.autofillHints,
    this.validator,
    this.onChanged,
    this.onSubmitted,
    this.prefixIcon,
    this.suffixBuilder,
  });

  final TextEditingController? controller;
  final String? label;
  final String? hint;
  final String? description;
  final bool obscureText;
  final bool enabled;
  final bool autofocus;
  final TextInputType? keyboardType;
  final TextInputAction textInputAction;
  final Iterable<String>? autofillHints;
  final FormFieldValidator<String>? validator;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final Widget? prefixIcon;
  final FFieldIconBuilder<FTextFieldStyle>? suffixBuilder;

  @override
  Widget build(BuildContext context) {
    final control = FTextFieldControl.managed(
      controller: controller,
      onChange: onChanged == null ? null : (value) => onChanged!(value.text),
    );
    final prefixBuilder = prefixIcon == null
        ? null
        : (BuildContext _, FTextFieldStyle _, Set<FTextFieldVariant> _) =>
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 10),
              child: prefixIcon,
            );

    if (obscureText) {
      return thudoEnsureForuiTheme(
        context,
        FTextFormField.password(
          control: control,
          label: label == null ? null : Text(label!),
          hint: hint,
          description: description == null ? null : Text(description!),
          enabled: enabled,
          autofocus: autofocus,
          keyboardType: keyboardType,
          textInputAction: textInputAction,
          autofillHints: autofillHints ?? const [AutofillHints.password],
          validator: validator,
          onSubmit: onSubmitted,
          prefixBuilder: prefixIcon == null
              ? null
              : (context, style, variants, obscureText) => Padding(
                    padding: const EdgeInsetsDirectional.only(start: 10),
                    child: prefixIcon,
                  ),
        ),
      );
    }

    return thudoEnsureForuiTheme(
      context,
      FTextFormField(
        control: control,
        label: label == null ? null : Text(label!),
        hint: hint,
        description: description == null ? null : Text(description!),
        enabled: enabled,
        autofocus: autofocus,
        keyboardType: keyboardType,
        textInputAction: textInputAction,
        autofillHints: autofillHints,
        validator: validator,
        onSubmit: onSubmitted,
        prefixBuilder: prefixBuilder,
        suffixBuilder: suffixBuilder,
      ),
    );
  }
}

/// Compact single-line status/timestamp pill designed for card top-right tool
/// clusters (e.g. `● 在线 19:47`, `● 缓存 19:47`, `● 过期 19:47`, `● 同步中`).
///
/// When [isStale] is true, renders a prominent red stale indicator (red dot,
/// red text, soft red pill surface and border) so expired cached data is
/// immediately distinguishable until a live refresh succeeds.
class ThudoCardHeaderStatusPill extends StatelessWidget {
  const ThudoCardHeaderStatusPill({
    super.key,
    required this.label,
    required this.dotColor,
    this.textColor,
    this.backgroundColor,
    this.borderColor,
    this.showDot = true,
    this.isStale = false,
    this.pulsing = false,
  });

  final String label;
  final Color dotColor;
  final Color? textColor;
  final Color? backgroundColor;
  final Color? borderColor;
  final bool showDot;
  final bool isStale;
  final bool pulsing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = theme.extension<ThudoThemeExtension>();
    final danger = tokens?.danger ?? scheme.error;
    final resolvedDot = isStale ? danger : dotColor;
    final resolvedText = isStale
        ? danger
        : (textColor ?? scheme.onSurfaceVariant);
    final resolvedBg =
        backgroundColor ??
        (isStale
            ? danger.withValues(alpha: 0.14)
            : scheme.surfaceContainerHighest.withValues(alpha: 0.52));
    final resolvedBorder =
        borderColor ?? (isStale ? danger.withValues(alpha: 0.42) : null);
    return Container(
      height: 22,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: resolvedBg,
        borderRadius: BorderRadius.circular(999),
        border: resolvedBorder == null
            ? null
            : Border.all(color: resolvedBorder, width: 0.8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (showDot) ...[
            if (pulsing)
              ThudoPulseDot(color: resolvedDot, size: 6.0, animate: true)
            else
              Container(
                width: 6.0,
                height: 6.0,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: resolvedDot,
                ),
              ),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              fontSize: 10.5,
              height: 1.0,
              fontWeight: isStale ? FontWeight.w600 : FontWeight.w500,
              color: resolvedText,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

/// Fixed-dimension compact icon button for card headers (info/help, refresh)
/// ensuring identical 26x26 hit area, visual center, and zero layout jitter
/// when transitioning to a loading spinner.
class ThudoCardHeaderIconButton extends StatelessWidget {
  const ThudoCardHeaderIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.loading = false,
    this.loadingLabel,
    this.dimension = 26,
  });

  final Widget icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final bool loading;
  final String? loadingLabel;
  final double dimension;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: dimension,
      child: IconButton(
        tooltip: tooltip,
        onPressed: loading ? null : onPressed,
        padding: EdgeInsets.zero,
        visualDensity: VisualDensity.compact,
        constraints: BoxConstraints.tightFor(width: dimension, height: dimension),
        splashRadius: dimension / 2,
        style: IconButton.styleFrom(
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: EdgeInsets.zero,
          minimumSize: Size.square(dimension),
          maximumSize: Size.square(dimension),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(7),
          ),
        ),
        icon: AnimatedSwitcher(
          duration: ThudoMotion.durationOf(context, ThudoMotion.fast),
          switchInCurve: ThudoMotion.standard,
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.85, end: 1.0).animate(animation),
              child: child,
            ),
          ),
          child: loading
              ? KeyedSubtree(
                  key: const ValueKey('header-btn-loading'),
                  child: ThudoActivityIndicator(
                    size: 13,
                    label: loadingLabel ?? tooltip ?? '正在刷新',
                  ),
                )
              : KeyedSubtree(
                  key: const ValueKey('header-btn-idle'),
                  child: icon,
                ),
        ),
      ),
    );
  }
}

/// Fixed-dimension tap-to-reveal tooltip icon button aligned to the exact same
/// 26x26 box and vertical baseline as [ThudoCardHeaderIconButton].
class ThudoCardHeaderInfoIcon extends StatelessWidget {
  const ThudoCardHeaderInfoIcon({
    super.key,
    required this.message,
    required this.icon,
    this.dimension = 26,
  });

  final String message;
  final Widget icon;
  final double dimension;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: message,
      triggerMode: TooltipTriggerMode.tap,
      child: SizedBox.square(
        dimension: dimension,
        child: Center(child: icon),
      ),
    );
  }
}

/// Unified top-right card header tool cluster:
/// `[Status/Time Pill] [Info/Help Icon] [Refresh Button] [Optional Trailing]`
/// all strictly vertically centered on the same baseline.
class ThudoCardHeaderTools extends StatelessWidget {
  const ThudoCardHeaderTools({
    super.key,
    this.status,
    this.info,
    this.refresh,
    this.trailing,
    this.gap = 2,
  });

  final Widget? status;
  final Widget? info;
  final Widget? refresh;
  final Widget? trailing;
  final double gap;

  @override
  Widget build(BuildContext context) {
    final items = <Widget>[
      ?status,
      ?info,
      ?refresh,
      ?trailing,
    ];
    if (items.isEmpty) return const SizedBox.shrink();
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) SizedBox(width: i == 1 && status != null ? 4 : gap),
          items[i],
        ],
      ],
    );
  }
}
