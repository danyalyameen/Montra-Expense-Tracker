// Renders app screens to PNG files for design review, without a device.
//
//   flutter test tool/screenshots/render_screenshots_test.dart \
//     --dart-define=SCREENSHOT_DIR=build/screenshots
//
// Not part of CI: it writes files instead of asserting.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:expense_tracker/app/app.dart';
import 'package:expense_tracker/app/router/app_router.dart';
import 'package:expense_tracker/core/config/app_config.dart';
import 'package:expense_tracker/core/locale/region_detector.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const String _outputDir = String.fromEnvironment(
  'SCREENSHOT_DIR',
  defaultValue: 'build/screenshots',
);

class _FixedRegion implements RegionDetector {
  const _FixedRegion(this.country);

  final String country;

  @override
  Future<String?> detectCountryCode() async => country;
}

Future<void> _loadFonts() async {
  Future<ByteData> file(String path) async =>
      ByteData.sublistView(await File(path).readAsBytes());

  final inter = FontLoader('Inter');
  for (final weight in [
    'Regular',
    'Medium',
    'SemiBold',
    'Bold',
    'ExtraBold',
    'Black',
  ]) {
    inter.addFont(file('assets/fonts/inter/Inter_28pt-$weight.ttf'));
  }
  await inter.load();

  final lucideDir =
      '${Platform.environment['PUB_CACHE'] ?? '${Platform.environment['HOME']}/.pub-cache'}'
      '/hosted/pub.dev/lucide_icons_flutter-4.0.5/assets';
  await (FontLoader(
    'packages/lucide_icons_flutter/Lucide',
  )..addFont(file('$lucideDir/lucide.ttf'))).load();
  await (FontLoader(
    'packages/lucide_icons_flutter/Lucide600',
  )..addFont(file('$lucideDir/build_font/LucideVariable-w600.ttf'))).load();

  // Material icons for the few Material widgets still in use (app bar back
  // button). `flutter test` sets FLUTTER_ROOT.
  final flutterRoot = Platform.environment['FLUTTER_ROOT'];
  if (flutterRoot != null) {
    await (FontLoader('MaterialIcons')..addFont(
          file(
            '$flutterRoot/bin/cache/artifacts/material_fonts/'
            'MaterialIcons-Regular.otf',
          ),
        ))
        .load();
  }
}

Future<void> _capture(WidgetTester tester, GlobalKey key, String name) async {
  await tester.runAsync(() async {
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 2);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('$_outputDir/$name.png')..createSync(recursive: true);
    file.writeAsBytesSync(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

Future<GlobalKey> _pumpApp(
  WidgetTester tester, {
  required Size size,
  String location = AppRoutes.home,
  String country = 'PK',
  bool settle = true,
}) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = size;
  addTearDown(tester.view.reset);
  final key = GlobalKey();
  await tester.pumpWidget(
    RepaintBoundary(
      key: key,
      child: App(
        config: const AppConfig.local(),
        regionDetector: _FixedRegion(country),
        initialLocation: location,
      ),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
  }
  return key;
}

/// Like `testWidgets`, but renders real shadows (flutter_test draws them as
/// solid shapes by default) and restores the setting before the framework's
/// end-of-test checks.
void _screenshot(String name, Future<void> Function(WidgetTester) body) {
  testWidgets(name, (tester) async {
    debugDisableShadows = false;
    try {
      await body(tester);
    } finally {
      debugDisableShadows = true;
    }
  });
}

void main() {
  const phone = Size(390, 844);

  setUpAll(_loadFonts);

  _screenshot('home', (tester) async {
    final key = await _pumpApp(tester, size: phone);
    await _capture(tester, key, '01_home_light');

    await tester.tap(find.bySemanticsLabel('Hide amounts'));
    await tester.pumpAndSettle();
    await _capture(tester, key, '02_home_privacy_mode');
  });

  _screenshot('settings and currency', (tester) async {
    final key = await _pumpApp(
      tester,
      size: phone,
      location: AppRoutes.settings,
    );
    await _capture(tester, key, '03_settings');

    await tester.tap(find.text('Currency'));
    await tester.pumpAndSettle();
    await _capture(tester, key, '04_currency_picker');
  });

  _screenshot('gallery', (tester) async {
    const tall = Size(390, 1900);
    final key = await _pumpApp(
      tester,
      size: tall,
      location: AppRoutes.componentGallery,
      settle: false,
    );
    await _capture(tester, key, '05_gallery_loading');

    await tester.tap(find.text('Show content'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Celebrate'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 550));
    await _capture(tester, key, '06_gallery_celebration');
    await tester.pumpAndSettle();
  });

  _screenshot('dark mode', (tester) async {
    final key = await _pumpApp(
      tester,
      size: phone,
      location: AppRoutes.settings,
    );
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    await _capture(tester, key, '07_home_dark');
  });

  _screenshot('tablet', (tester) async {
    final key = await _pumpApp(
      tester,
      size: const Size(1194, 834),
      location: AppRoutes.settings,
      country: 'DE',
    );
    await _capture(tester, key, '08_tablet_settings');
  });
}
