import 'package:material_ui/material_ui.dart';

abstract final class ThudoTypography {
  static const List<String> fontFamilyFallback = <String>[
    'SF Pro Display',
    'PingFang SC',
    'Noto Sans CJK SC',
    'sans-serif',
  ];

  static TextTheme forScheme(ColorScheme scheme) {
    return _base.apply(
      bodyColor: scheme.onSurface,
      displayColor: scheme.onSurface,
    );
  }

  static TextTheme get _base => TextTheme(
    displayLarge: _style(40, FontWeight.w700, 1.1, -0.5),
    displayMedium: _style(32, FontWeight.w700, 1.15, -0.25),
    displaySmall: _style(28, FontWeight.w700, 1.2),
    headlineLarge: _style(24, FontWeight.w700, 1.25),
    headlineMedium: _style(20, FontWeight.w700, 1.3),
    headlineSmall: _style(18, FontWeight.w700, 1.35),
    titleLarge: _style(17, FontWeight.w700, 1.4),
    titleMedium: _style(15, FontWeight.w600, 1.4),
    titleSmall: _style(13, FontWeight.w600, 1.35, 0.1),
    bodyLarge: _style(16, FontWeight.w400, 1.5),
    bodyMedium: _style(14, FontWeight.w400, 1.45),
    bodySmall: _style(12, FontWeight.w400, 1.4),
    labelLarge: _style(14, FontWeight.w600, 1.3),
    labelMedium: _style(12, FontWeight.w600, 1.3, 0.1),
    labelSmall: _style(11, FontWeight.w600, 1.3, 0.2),
  );

  static TextStyle _style(
    double fontSize,
    FontWeight fontWeight,
    double height, [
    double? letterSpacing,
  ]) {
    return TextStyle(
      fontSize: fontSize,
      fontWeight: fontWeight,
      height: height,
      letterSpacing: letterSpacing,
      fontFamilyFallback: fontFamilyFallback,
    );
  }
}
