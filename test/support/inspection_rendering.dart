import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:thudo/core/core.dart';

/// Test-only fonts for inspectable local screenshots. Fonts stay outside Git.
Future<bool> loadInspectionFonts(WidgetTester tester) async {
  var loadedCjk = false;
  await tester.runAsync(() async {
    final manifest =
        jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
    for (final entry in manifest.cast<Map<String, dynamic>>()) {
      final loader = FontLoader(entry['family'] as String);
      for (final font
          in (entry['fonts'] as List).cast<Map<String, dynamic>>()) {
        loader.addFont(rootBundle.load(font['asset'] as String));
      }
      await loader.load();
    }
    final latinFont = File('/System/Library/Fonts/SFNS.ttf');
    if (await latinFont.exists()) {
      final bytes = await latinFont.readAsBytes();
      for (final family in ['Roboto', '.SF UI Text', '.SF UI Display']) {
        await ui.loadFontFromList(bytes, fontFamily: family);
      }
    }
    for (final path in [
      '/System/Library/Fonts/PingFang.ttc',
      '/System/Library/Fonts/Hiragino Sans GB.ttc',
      '/System/Library/Fonts/STHeiti Light.ttc',
      '/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc',
    ]) {
      final font = File(path);
      if (!await font.exists()) continue;
      final bytes = await font.readAsBytes();
      await ui.loadFontFromList(bytes, fontFamily: 'ExperienceInspection');
      await ui.loadFontFromList(bytes, fontFamily: 'PingFang SC');
      loadedCjk = true;
      break;
    }
  });
  return loadedCjk;
}

ThemeData inspectionMaterialTheme(bool loadedCjk) {
  final theme = ThudoTheme.light();
  return loadedCjk
      ? theme.copyWith(
          textTheme: theme.textTheme.apply(fontFamily: 'ExperienceInspection'),
          primaryTextTheme: theme.primaryTextTheme.apply(
            fontFamily: 'ExperienceInspection',
          ),
          appBarTheme: theme.appBarTheme.copyWith(
            titleTextStyle: theme.textTheme.titleLarge?.copyWith(
              fontFamily: 'ExperienceInspection',
            ),
          ),
        )
      : theme;
}

FThemeData inspectionForuiTheme(bool loadedCjk) {
  final typeface = FTypeface.inherit(
    colors: FColors.neutralLight,
    touch: false,
    fontFamilyFallback: [if (loadedCjk) 'ExperienceInspection'],
  );
  return FThemeData(
    touch: false,
    colors: FColors.neutralLight,
    typography: FTypography(display: typeface, body: typeface),
  );
}

Future<void> captureInspection(
  WidgetTester tester,
  GlobalKey key,
  String name,
) async {
  await tester.runAsync(() async {
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 1);
    try {
      final data = (await image.toByteData(format: ui.ImageByteFormat.png))!;
      final file = File('.local/experience-regression/screenshots/$name.png');
      await file.parent.create(recursive: true);
      await file.writeAsBytes(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
    } finally {
      image.dispose();
    }
  });
}
