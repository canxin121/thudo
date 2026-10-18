import 'package:flutter/material.dart';

abstract final class ShuimuliPalette {
  static const brand = Color(0xFF176B58);
  static const brandDeep = Color(0xFF105344);
  static const success = Color(0xFF187A55);
  static const successDark = Color(0xFF62D9A3);
  static const warning = Color(0xFF9A5F00);
  static const warningDark = Color(0xFFF4BA68);
  static const danger = Color(0xFFB3261E);
  static const dangerDark = Color(0xFFFFB4AB);
  static const info = Color(0xFF006A83);
  static const infoDark = Color(0xFF7DD8F5);
}

@immutable
final class ShuimuliColors {
  const ShuimuliColors({
    required this.scheme,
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

  final ColorScheme scheme;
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

  static final light = _create(Brightness.light);
  static final dark = _create(Brightness.dark);

  static ShuimuliColors _create(Brightness brightness) {
    final isLight = brightness == Brightness.light;
    final canvas = isLight ? const Color(0xFFF5F7F6) : const Color(0xFF101217);
    final scheme =
        ColorScheme.fromSeed(
          seedColor: ShuimuliPalette.brand,
          brightness: brightness,
        ).copyWith(
          surface: canvas,
          surfaceContainerLowest: isLight
              ? Colors.white
              : const Color(0xFF0B0C10),
          surfaceContainerLow: isLight
              ? const Color(0xFFF0F4F1)
              : const Color(0xFF17191F),
          surfaceContainer: isLight
              ? const Color(0xFFE9EFEC)
              : const Color(0xFF1C1F26),
          surfaceContainerHigh: isLight
              ? const Color(0xFFE2EAE5)
              : const Color(0xFF262932),
          surfaceContainerHighest: isLight
              ? const Color(0xFFDCE5DF)
              : const Color(0xFF31343E),
          outline: isLight ? const Color(0xFF6E7C77) : const Color(0xFF9295A3),
          outlineVariant: isLight
              ? const Color(0xFFDCE5DF)
              : const Color(0xFF454852),
        );

    return ShuimuliColors(
      scheme: scheme,
      canvas: canvas,
      surfaceSubtle: scheme.surfaceContainerLow,
      surfaceRaised: isLight
          ? scheme.surfaceContainerLowest
          : scheme.surfaceContainerHigh,
      surfaceSunken: isLight
          ? scheme.surfaceContainerHighest
          : scheme.surfaceContainerLowest,
      success: isLight ? ShuimuliPalette.success : ShuimuliPalette.successDark,
      onSuccess: isLight ? Colors.white : const Color(0xFF003822),
      warning: isLight ? ShuimuliPalette.warning : ShuimuliPalette.warningDark,
      onWarning: isLight ? Colors.white : const Color(0xFF3B2000),
      danger: isLight ? ShuimuliPalette.danger : ShuimuliPalette.dangerDark,
      onDanger: isLight ? Colors.white : const Color(0xFF690005),
      info: isLight ? ShuimuliPalette.info : ShuimuliPalette.infoDark,
      onInfo: isLight ? Colors.white : const Color(0xFF003544),
      focusRing: scheme.primary,
    );
  }
}
