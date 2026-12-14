import 'package:material_ui/material_ui.dart';

import 'thudo_colors.dart';

@immutable
final class ThudoThemeExtension extends ThemeExtension<ThudoThemeExtension> {
  const ThudoThemeExtension({
    required this.canvas,
    required this.surfaceSubtle,
    required this.surfaceRaised,
    required this.surfaceSunken,
    this.border = const Color(0xFF2B2F3E),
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

  factory ThudoThemeExtension.fromColors(ThudoColors colors) {
    return ThudoThemeExtension(
      canvas: colors.canvas,
      surfaceSubtle: colors.surfaceSubtle,
      surfaceRaised: colors.surfaceRaised,
      surfaceSunken: colors.surfaceSunken,
      border: colors.border,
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
  final Color border;
  final Color success;
  final Color onSuccess;
  final Color warning;
  final Color onWarning;
  final Color danger;
  final Color onDanger;
  final Color info;
  final Color onInfo;
  final Color focusRing;

  static ThudoThemeExtension of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<ThudoThemeExtension>() ??
        ThudoThemeExtension.fromColors(
          theme.brightness == Brightness.dark
              ? ThudoColors.dark
              : ThudoColors.light,
        );
  }

  @override
  ThudoThemeExtension copyWith({
    Color? canvas,
    Color? surfaceSubtle,
    Color? surfaceRaised,
    Color? surfaceSunken,
    Color? border,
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
    return ThudoThemeExtension(
      canvas: canvas ?? this.canvas,
      surfaceSubtle: surfaceSubtle ?? this.surfaceSubtle,
      surfaceRaised: surfaceRaised ?? this.surfaceRaised,
      surfaceSunken: surfaceSunken ?? this.surfaceSunken,
      border: border ?? this.border,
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
  ThudoThemeExtension lerp(covariant ThudoThemeExtension? other, double t) {
    if (other == null) {
      return this;
    }
    return ThudoThemeExtension(
      canvas: Color.lerp(canvas, other.canvas, t)!,
      surfaceSubtle: Color.lerp(surfaceSubtle, other.surfaceSubtle, t)!,
      surfaceRaised: Color.lerp(surfaceRaised, other.surfaceRaised, t)!,
      surfaceSunken: Color.lerp(surfaceSunken, other.surfaceSunken, t)!,
      border: Color.lerp(border, other.border, t)!,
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
