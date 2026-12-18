import 'package:material_ui/material_ui.dart';

/// Unified motion tokens and accessibility-aware animation helpers for THUdo.
abstract final class ThudoMotion {
  static const Duration instant = Duration.zero;
  static const Duration fast = Duration(milliseconds: 140);
  static const Duration normal = Duration(milliseconds: 220);
  static const Duration medium = Duration(milliseconds: 280);
  static const Duration slow = Duration(milliseconds: 460);
  static const Duration shimmer = Duration(milliseconds: 1350);

  static const Curve standard = Curves.easeOutCubic;
  static const Curve emphasized = Curves.easeInOutCubicEmphasized;
  static const Curve decelerate = Curves.easeOutQuart;
  static const Curve spring = Curves.easeOutBack;

  /// Returns `true` when running inside Flutter's widget test harness so
  /// infinite tickers (shimmer, pulse dots) do not stall `pumpAndSettle`.
  static bool get isTestBinding =>
      WidgetsBinding.instance.runtimeType.toString().contains('TestWidgets');

  /// Respects the platform "Reduce Motion" / "Disable Animations" setting.
  static bool shouldReduceMotion(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context);

  /// Whether continuous looping animations (shimmer, pulse dot, indeterminate
  /// progress) should run in the current context.
  static bool shouldAnimateLoop(BuildContext context) =>
      !shouldReduceMotion(context) &&
      !isTestBinding &&
      TickerMode.valuesOf(context).enabled;

  /// Returns [Duration.zero] when reduced motion is enabled, otherwise [duration].
  static Duration durationOf(BuildContext context, Duration duration) =>
      shouldReduceMotion(context) ? Duration.zero : duration;
}

/// Drop-in [AnimatedSwitcher] pre-configured with THUdo motion tokens,
/// reduced-motion support, and optional directional slide offset.
class ThudoAnimatedSwitcher extends StatelessWidget {
  const ThudoAnimatedSwitcher({
    super.key,
    required this.child,
    this.duration = ThudoMotion.normal,
    this.reverseDuration,
    this.switchInCurve = ThudoMotion.standard,
    this.switchOutCurve = Curves.easeInCubic,
    this.slideOffset,
    this.alignment = Alignment.topCenter,
  });

  final Widget child;
  final Duration duration;
  final Duration? reverseDuration;
  final Curve switchInCurve;
  final Curve switchOutCurve;
  final Offset? slideOffset;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) {
    final effectiveDuration = ThudoMotion.durationOf(context, duration);
    final effectiveReverse = reverseDuration == null
        ? null
        : ThudoMotion.durationOf(context, reverseDuration!);

    return AnimatedSwitcher(
      duration: effectiveDuration,
      reverseDuration: effectiveReverse,
      switchInCurve: switchInCurve,
      switchOutCurve: switchOutCurve,
      layoutBuilder: (currentChild, previousChildren) => Stack(
        alignment: alignment,
        children: [
          ...previousChildren,
          ?currentChild,
        ],
      ),
      transitionBuilder: (child, animation) {
        if (effectiveDuration == Duration.zero) {
          return child;
        }
        final fade = FadeTransition(opacity: animation, child: child);
        if (slideOffset == null) {
          return fade;
        }
        final curved = CurvedAnimation(
          parent: animation,
          curve: switchInCurve,
          reverseCurve: switchOutCurve,
        );
        return SlideTransition(
          position: Tween<Offset>(
            begin: slideOffset!,
            end: Offset.zero,
          ).animate(curved),
          child: fade,
        );
      },
      child: child,
    );
  }
}

/// Smoothly reveals or collapses an optional child (banners, alerts, form
/// sections) with synchronized height and opacity transitions.
class ThudoAnimatedReveal extends StatelessWidget {
  const ThudoAnimatedReveal({
    super.key,
    required this.visible,
    required this.child,
    this.duration = ThudoMotion.normal,
    this.curve = ThudoMotion.standard,
    this.alignment = Alignment.topCenter,
  });

  final bool visible;
  final Widget child;
  final Duration duration;
  final Curve curve;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) {
    final effectiveDuration = ThudoMotion.durationOf(context, duration);
    return ClipRect(
      child: AnimatedSize(
        duration: effectiveDuration,
        curve: curve,
        alignment: alignment,
        child: AnimatedOpacity(
          opacity: visible ? 1.0 : 0.0,
          duration: effectiveDuration,
          curve: curve,
          child: visible
              ? child
              : const SizedBox(width: double.infinity, height: 0),
        ),
      ),
    );
  }
}

/// Reusable smooth expand/collapse container for disclosure panels and filters.
class ThudoCollapsibleSection extends StatelessWidget {
  const ThudoCollapsibleSection({
    super.key,
    required this.expanded,
    required this.child,
    this.duration = ThudoMotion.normal,
    this.curve = ThudoMotion.standard,
    this.alignment = Alignment.topCenter,
  });

  final bool expanded;
  final Widget child;
  final Duration duration;
  final Curve curve;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) {
    return ThudoAnimatedReveal(
      visible: expanded,
      duration: duration,
      curve: curve,
      alignment: alignment,
      child: child,
    );
  }
}

/// Rotating chevron icon synchronized with an [expanded] boolean.
class ThudoExpandChevron extends StatelessWidget {
  const ThudoExpandChevron({
    super.key,
    required this.expanded,
    this.size = 18,
    this.color,
    this.duration = ThudoMotion.normal,
  });

  final bool expanded;
  final double size;
  final Color? color;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    return AnimatedRotation(
      turns: expanded ? 0.5 : 0.0,
      duration: ThudoMotion.durationOf(context, duration),
      curve: ThudoMotion.standard,
      child: Icon(
        Icons.expand_more_rounded,
        size: size,
        color: color ?? Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    );
  }
}

/// Fixed-height progress bar slot that fades in/out without causing vertical
/// layout shifts (CLS) during background SWR refreshes.
class ThudoFixedProgressSlot extends StatelessWidget {
  const ThudoFixedProgressSlot({
    super.key,
    required this.active,
    this.height = 2.5,
    this.value,
    this.color,
    this.backgroundColor,
    this.borderRadius,
  });

  final bool active;
  final double height;
  final double? value;
  final Color? color;
  final Color? backgroundColor;
  final BorderRadiusGeometry? borderRadius;

  @override
  Widget build(BuildContext context) {
    final duration = ThudoMotion.durationOf(context, ThudoMotion.fast);
    final animateIndeterminate =
        value == null && ThudoMotion.shouldAnimateLoop(context);
    final resolvedValue = value ?? (animateIndeterminate ? null : 0.65);

    Widget indicator = RepaintBoundary(
      child: LinearProgressIndicator(
        minHeight: height,
        value: resolvedValue,
        color: color,
        backgroundColor: backgroundColor ?? Colors.transparent,
      ),
    );
    if (borderRadius != null) {
      indicator = ClipRRect(borderRadius: borderRadius!, child: indicator);
    }

    return SizedBox(
      height: height,
      width: double.infinity,
      child: AnimatedOpacity(
        opacity: active ? 1.0 : 0.0,
        duration: duration,
        curve: ThudoMotion.standard,
        child: active ? indicator : const SizedBox.shrink(),
      ),
    );
  }
}

/// Keeps previous content visible during explicit cross-entity switching (e.g.
/// changing semester or school year) with a very light dim.
///
/// Do NOT wrap same-context SWR/cached refreshes with this widget: cached data
/// must remain at full 1.0 opacity and 100% interactive while refreshing in the
/// background (use [ThudoFixedProgressSlot] or header refresh spinners instead).
class ThudoStaleOverlay extends StatelessWidget {
  const ThudoStaleOverlay({
    super.key,
    required this.stale,
    required this.child,
    this.staleOpacity = 0.86,
    this.blockInteraction = false,
    this.duration = ThudoMotion.fast,
  });

  final bool stale;
  final Widget child;
  final double staleOpacity;
  final bool blockInteraction;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    return AbsorbPointer(
      absorbing: stale && blockInteraction,
      child: AnimatedOpacity(
        opacity: stale ? staleOpacity : 1.0,
        duration: ThudoMotion.durationOf(context, duration),
        curve: ThudoMotion.standard,
        child: child,
      ),
    );
  }
}

/// Single-shot entrance fade + subtle upward slide for newly mounted cards or
/// sections, automatically bypassed when reduced motion is enabled.
class ThudoFadeSlideIn extends StatelessWidget {
  const ThudoFadeSlideIn({
    super.key,
    required this.child,
    this.duration = ThudoMotion.normal,
    this.offsetY = 8,
    this.curve = ThudoMotion.standard,
  });

  final Widget child;
  final Duration duration;
  final double offsetY;
  final Curve curve;

  @override
  Widget build(BuildContext context) {
    final effectiveDuration = ThudoMotion.durationOf(context, duration);
    if (effectiveDuration == Duration.zero || ThudoMotion.isTestBinding) {
      return child;
    }
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0.0, end: 1.0),
      duration: effectiveDuration,
      curve: curve,
      child: child,
      builder: (context, t, builtChild) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, offsetY * (1.0 - t)),
          child: builtChild,
        ),
      ),
    );
  }
}

/// Smooth image frame builder that cross-fades decoded images over an optional
/// [placeholder] to prevent jarring white-flash pop-ins.
ImageFrameBuilder thudoImageFrameBuilder({
  Widget? placeholder,
  Duration duration = ThudoMotion.normal,
}) {
  return (
    BuildContext context,
    Widget child,
    int? frame,
    bool wasSynchronouslyLoaded,
  ) {
    if (wasSynchronouslyLoaded) {
      return child;
    }
    final effectiveDuration = ThudoMotion.durationOf(context, duration);
    final loaded = frame != null;
    if (placeholder == null) {
      return AnimatedOpacity(
        opacity: loaded ? 1.0 : 0.0,
        duration: effectiveDuration,
        curve: ThudoMotion.standard,
        child: child,
      );
    }
    return Stack(
      fit: StackFit.passthrough,
      children: [
        if (!loaded) placeholder,
        AnimatedOpacity(
          opacity: loaded ? 1.0 : 0.0,
          duration: effectiveDuration,
          curve: ThudoMotion.standard,
          child: child,
        ),
      ],
    );
  };
}

/// Crisp desktop page transition: fast fade with a subtle horizontal glide.
class ThudoDesktopPageTransitionsBuilder extends PageTransitionsBuilder {
  const ThudoDesktopPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (ThudoMotion.shouldReduceMotion(context)) {
      return child;
    }
    final curved = CurvedAnimation(
      parent: animation,
      curve: ThudoMotion.standard,
      reverseCurve: Curves.easeInCubic,
    );
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0.025, 0),
          end: Offset.zero,
        ).animate(curved),
        child: child,
      ),
    );
  }
}

/// Builds a platform-appropriate [PageRoute] that inherits [ThudoTheme]'s
/// `pageTransitionsTheme`.
PageRoute<T> thudoPageRoute<T>({
  required WidgetBuilder builder,
  RouteSettings? settings,
  bool fullscreenDialog = false,
}) {
  return MaterialPageRoute<T>(
    builder: builder,
    settings: settings,
    fullscreenDialog: fullscreenDialog,
  );
}
