import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:night_test/l10n/app_text.dart';
import 'package:night_test/ui/theme.dart';

/// The phone the design was drawn for.
const designPhone = Size(390, 844);

/// Tests draw text as blocks until the real fonts are loaded.
Future<void> loadFonts() async {
  final sdk = File(Platform.resolvedExecutable).absolute.path
      .split('/bin/cache/')
      .first;
  Future<ByteData> read(String path) async =>
      ByteData.sublistView(await File(path).readAsBytes());
  await (FontLoader(
    appFont,
  )..addFont(read('assets/fonts/AtkinsonHyperlegibleNext.ttf'))).load();
  await (FontLoader('MaterialIcons')..addFont(
        read(
          '$sdk/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
        ),
      ))
      .load();
}

/// Shows [screen] the way the app would, on a phone of the given size.
Future<void> showScreen(
  WidgetTester tester,
  Widget screen, {
  Size size = designPhone,
  double textScale = 1,
  Locale locale = const Locale('en'),
}) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = size
    ..padding = const FakeViewPadding(top: 48, bottom: 20);
  tester.platformDispatcher
    ..alwaysUse24HourFormatTestValue = true
    ..textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: locale,
      theme: nightTheme,
      supportedLocales: AppText.supportedLocales,
      localizationsDelegates: const [
        AppText.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      home: screen,
    ),
  );
  await tester.pump(const Duration(seconds: 1));
}

/// Compares what is on screen with `pictures/<name>.png` beside the test.
///
/// The pictures are drawn on Linux, where letters come out slightly different
/// from a Mac, so other systems skip the comparison. Redraw them with
/// `flutter test --update-goldens`, and look at each one before committing.
Future<void> expectPicture(String name) async {
  if (!Platform.isLinux) return;
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('pictures/$name.png'),
  );
}
