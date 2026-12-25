import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:night_test/l10n/app_text.dart';

/// Plays the tour that is on screen by hand, without "Show me", and calls
/// [look] at each moment on the way.
Future<void> playTour(
  WidgetTester tester,
  AppText words,
  Future<void> Function(String moment) look,
) async {
  Future<void> settle() async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
  }

  Future<void> tap(Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pump();
    await tester.tap(finder);
    await settle();
  }

  await look('start');
  await tap(find.text(words.tourStart));
  await look('pair');
  await tester.ensureVisible(find.text(words.tourPairHint));
  await tester.pump();
  await tester.drag(find.text(words.tourPairHint), const Offset(0, -120));
  await settle();
  await look('paired');

  await tap(find.text(words.tourNext));
  await look('cry');
  for (var i = 0; i < 4; i++) {
    await tap(find.bySemanticsLabel(words.tourCryTarget));
    if (i == 1) await look('noise');
  }
  await look('crying');

  await tap(find.text(words.tourNext));
  await look('look');
  await tester.ensureVisible(find.byType(Slider));
  await tester.pump();
  await tester.tapAt(tester.getCenter(find.byType(Slider)));
  await settle();
  await tap(find.bySemanticsLabel(words.nurseryLightWarm));
  await look('looked');

  await tap(find.text(words.tourNext));
  await look('lost');
  await tap(find.bySemanticsLabel(words.tourLostTarget));
  await tester.pump(const Duration(milliseconds: 700));
  await look('checking');
  await tester.pump(const Duration(seconds: 5));
  await settle();
  await look('known');

  await tap(find.text(words.tourSeeMorning));
  await look('morning');
}
