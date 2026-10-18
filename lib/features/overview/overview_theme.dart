import 'package:flutter/material.dart';
import '../../core/design_system/shuimuli_theme_extension.dart';

abstract final class ShuimuliColors {
  static OverviewColors of(BuildContext context) => OverviewColors(
    Theme.of(context).colorScheme,
    ShuimuliThemeExtension.of(context),
  );
  static const background = Color(0xFFF5F7F6);
  static const surface = Color(0xFFFFFFFF);
  static const surfaceSubtle = Color(0xFFF0F4F1);
  static const surfaceSunken = Color(0xFFE9EFEC);
  static const ink = Color(0xFF17211E);
  static const muted = Color(0xFF6E7C77);
  static const faint = Color(0xFF9AA7A2);
  static const border = Color(0xFFE3EAE6);
  static const borderStrong = Color(0xFFC8D4CE);
  static const primary = Color(0xFF176B58);
  static const primarySoft = Color(0xFFE3F1EC);
  static const amber = Color(0xFFB77724);
  static const amberSoft = Color(0xFFFBF1DE);
  static const violet = Color(0xFF7164A6);
  static const violetSoft = Color(0xFFF0EDFA);
  static const danger = Color(0xFFB84B4B);
  static const skeleton = Color(0xFFE9EFEC);
}

/// The overview and its navigation use the same active theme as Material.
/// Static brand swatches above remain available for data fixtures, but rendered
/// surfaces and text must resolve this palette from their BuildContext.
class OverviewColors {
  const OverviewColors(this.scheme, this.tokens);
  final ColorScheme scheme;
  final ShuimuliThemeExtension tokens;

  Color get background => tokens.canvas;
  Color get surface => tokens.surfaceRaised;
  Color get surfaceSubtle => tokens.surfaceSubtle;
  Color get surfaceSunken => tokens.surfaceSunken;
  Color get ink => scheme.onSurface;
  Color get muted => scheme.onSurfaceVariant;
  Color get faint => scheme.onSurfaceVariant;
  Color get border => scheme.outlineVariant;
  Color get borderStrong => scheme.outline;
  Color get primary => scheme.primary;
  Color get primarySoft => scheme.primaryContainer;
  Color get amber => tokens.warning;
  Color get amberSoft => tokens.warning.withValues(alpha: 0.12);
  Color get violet => scheme.brightness == Brightness.dark
      ? const Color(0xFFCEC2FF)
      : const Color(0xFF7164A6);
  Color get violetSoft => violet.withValues(alpha: 0.12);
  Color get danger => tokens.danger;
  Color get skeleton => scheme.surfaceContainerHighest;
}

abstract final class ShuimuliMetrics {
  static const cardRadius = 22.0;
  static const smallRadius = 12.0;
  static const controlRadius = 14.0;
  static const pageMaxWidth = 1240.0;
}
