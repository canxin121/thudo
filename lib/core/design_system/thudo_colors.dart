import 'package:material_ui/material_ui.dart';

abstract final class ThudoPalette {
  static const brand = Color(0xFF6A1B7A);
  static const brandDeep = Color(0xFF4B1158);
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
final class ThudoColors {
  const ThudoColors({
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

  static ThudoColors _create(Brightness brightness) {
    final isLight = brightness == Brightness.light;
    final canvas = isLight ? const Color(0xFFF7F6F9) : const Color(0xFF111015);
    final scheme =
        ColorScheme.fromSeed(
          seedColor: ThudoPalette.brand,
          brightness: brightness,
        ).copyWith(
          surface: canvas,
          surfaceContainerLowest: isLight
              ? Colors.white
              : const Color(0xFF0C0B10),
          surfaceContainerLow: isLight
              ? const Color(0xFFF2EFF6)
              : const Color(0xFF18161E),
          surfaceContainer: isLight
              ? const Color(0xFFECE8F2)
              : const Color(0xFF1E1B26),
          surfaceContainerHigh: isLight
              ? const Color(0xFFE5DFEE)
              : const Color(0xFF272331),
          surfaceContainerHighest: isLight
              ? const Color(0xFFDDD6E8)
              : const Color(0xFF322D3E),
          outline: isLight ? const Color(0xFF746B80) : const Color(0xFF968EA3),
          outlineVariant: isLight
              ? const Color(0xFFE3DDE9)
              : const Color(0xFF3E384B),
        );

    return ThudoColors(
      scheme: scheme,
      canvas: canvas,
      surfaceSubtle: scheme.surfaceContainerLow,
      surfaceRaised: isLight
          ? scheme.surfaceContainerLowest
          : scheme.surfaceContainerHigh,
      surfaceSunken: isLight
          ? scheme.surfaceContainerHighest
          : scheme.surfaceContainerLowest,
      success: isLight ? ThudoPalette.success : ThudoPalette.successDark,
      onSuccess: isLight ? Colors.white : const Color(0xFF003822),
      warning: isLight ? ThudoPalette.warning : ThudoPalette.warningDark,
      onWarning: isLight ? Colors.white : const Color(0xFF3B2000),
      danger: isLight ? ThudoPalette.danger : ThudoPalette.dangerDark,
      onDanger: isLight ? Colors.white : const Color(0xFF690005),
      info: isLight ? ThudoPalette.info : ThudoPalette.infoDark,
      onInfo: isLight ? Colors.white : const Color(0xFF003544),
      focusRing: scheme.primary,
    );
  }
}
