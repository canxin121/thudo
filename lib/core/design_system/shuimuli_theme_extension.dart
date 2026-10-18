import 'package:flutter/material.dart';

import 'shuimuli_colors.dart';

@immutable
final class ShuimuliThemeExtension extends ThemeExtension<ShuimuliThemeExtension> {
  const ShuimuliThemeExtension({
    required this.canvas,
    required this.surfaceSubtle,
    required this.surfaceRaised,
    required this.surfaceSunken,
    required this.success,
    required this.onSuccess,
    required this.warning,
    required this.onWarning,
    required this.danger,
    required this.onDanger,
    required this.info,
    required this.onInfo,
    required this.focusRing,
  });

  factory ShuimuliThemeExtension.fromColors(ShuimuliColors colors) {
    return ShuimuliThemeExtension(
      canvas: colors.canvas,
      surfaceSubtle: colors.surfaceSubtle,
      surfaceRaised: colors.surfaceRaised,
      surfaceSunken: colors.surfaceSunken,
      success: colors.success,
      onSuccess: colors.onSuccess,
      warning: colors.warning,
      onWarning: colors.onWarning,
      danger: colors.danger,
      onDanger: colors.onDanger,
      info: colors.info,
      onInfo: colors.onInfo,
      focusRing: colors.focusRing,
    );
  }

  final Color canvas;
  final Color surfaceSubtle;
  final Color surfaceRaised;
  final Color surfaceSunken;
  final Color success;
  final Color onSuccess;
  final Color warning;
  final Color onWarning;
  final Color danger;
  final Color onDanger;
  final Color info;
  final Color onInfo;
  final Color focusRing;

  static ShuimuliThemeExtension of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<ShuimuliThemeExtension>() ??
        ShuimuliThemeExtension.fromColors(
          theme.brightness == Brightness.dark
              ? ShuimuliColors.dark
              : ShuimuliColors.light,
        );
  }

  @override
  ShuimuliThemeExtension copyWith({
    Color? canvas,
    Color? surfaceSubtle,
    Color? surfaceRaised,
    Color? surfaceSunken,
    Color? success,
    Color? onSuccess,
    Color? warning,
    Color? onWarning,
    Color? danger,
    Color? onDanger,
    Color? info,
    Color? onInfo,
    Color? focusRing,
  }) {
    return ShuimuliThemeExtension(
      canvas: canvas ?? this.canvas,
      surfaceSubtle: surfaceSubtle ?? this.surfaceSubtle,
      surfaceRaised: surfaceRaised ?? this.surfaceRaised,
      surfaceSunken: surfaceSunken ?? this.surfaceSunken,
      success: success ?? this.success,
      onSuccess: onSuccess ?? this.onSuccess,
      warning: warning ?? this.warning,
      onWarning: onWarning ?? this.onWarning,
      danger: danger ?? this.danger,
      onDanger: onDanger ?? this.onDanger,
      info: info ?? this.info,
      onInfo: onInfo ?? this.onInfo,
      focusRing: focusRing ?? this.focusRing,
    );
  }

  @override
  ShuimuliThemeExtension lerp(covariant ShuimuliThemeExtension? other, double t) {
    if (other == null) {
      return this;
    }
    return ShuimuliThemeExtension(
      canvas: Color.lerp(canvas, other.canvas, t)!,
      surfaceSubtle: Color.lerp(surfaceSubtle, other.surfaceSubtle, t)!,
      surfaceRaised: Color.lerp(surfaceRaised, other.surfaceRaised, t)!,
      surfaceSunken: Color.lerp(surfaceSunken, other.surfaceSunken, t)!,
      success: Color.lerp(success, other.success, t)!,
      onSuccess: Color.lerp(onSuccess, other.onSuccess, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      onWarning: Color.lerp(onWarning, other.onWarning, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      onDanger: Color.lerp(onDanger, other.onDanger, t)!,
      info: Color.lerp(info, other.info, t)!,
      onInfo: Color.lerp(onInfo, other.onInfo, t)!,
      focusRing: Color.lerp(focusRing, other.focusRing, t)!,
    );
  }
}
