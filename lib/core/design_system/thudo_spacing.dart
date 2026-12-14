import 'package:material_ui/material_ui.dart';

abstract final class ThudoSpacing {
  static const double unit = 4;
  static const double xxs = unit;
  static const double xs = unit * 2;
  static const double sm = unit * 3;
  static const double md = unit * 4;
  static const double lg = unit * 6;
  static const double xl = unit * 8;
  static const double xxl = unit * 10;
  static const double xxxl = unit * 12;

  static const EdgeInsets screen = EdgeInsets.symmetric(
    horizontal: lg,
    vertical: xl,
  );
  static const EdgeInsets compactScreen = EdgeInsets.symmetric(
    horizontal: md,
    vertical: lg,
  );
  static const EdgeInsets card = EdgeInsets.all(lg);
  static const EdgeInsets compactCard = EdgeInsets.all(md);
  static const EdgeInsets listItem = EdgeInsets.symmetric(
    horizontal: lg,
    vertical: md,
  );
  static const EdgeInsets input = EdgeInsets.symmetric(
    horizontal: lg,
    vertical: md,
  );
  static const EdgeInsets button = EdgeInsets.symmetric(
    horizontal: lg,
    vertical: sm,
  );
}

/// Unified top navigation bar geometry shared by Forui [FHeader.nested]
/// and Material [AppBar] fallback across every secondary/detail page.
///
/// Pixel contract (from the left edge of the viewport / SafeArea):
/// - Outer horizontal padding: `12.0`
/// - Back button hit box: `40.0 x 40.0` (left `12.0`, center `32.0`, right `52.0`)
/// - Back icon (`22.0` inside `9.0` padding): left `21.0`, center `32.0`, right `43.0`
/// - Title gap after back button box: `10.0` (title left `62.0`, icon-to-title gap `19.0`)
/// - Title left when no leading widget is present: `22.0` (`12.0 + 10.0`)
abstract final class ThudoHeaderMetrics {
  static const double horizontalPadding = 12;
  static const double topPadding = 8;
  static const double bottomPadding = 10;
  static const EdgeInsets headerPadding = EdgeInsets.fromLTRB(
    horizontalPadding,
    topPadding,
    horizontalPadding,
    bottomPadding,
  );
  static const double backIconSize = 22;
  static const double backButtonPadding = 9;
  static const double backButtonSize = backIconSize + backButtonPadding * 2;
  static const double titleSpacing = 10;
  static const double titleLeadingInsetWithoutBack =
      horizontalPadding + titleSpacing;
  static const double materialLeadingWidth = horizontalPadding + backButtonSize;
}
