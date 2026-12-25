import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:night_test/home_screen.dart';
import 'package:night_test/l10n/app_text.dart';
import 'package:night_test/language.dart';
import 'package:night_test/setup/model.dart';
import 'package:night_test/setup/role_screen.dart';
import 'package:night_test/tools/test_plan.dart';
import 'package:night_test/tour/tour_screen.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../support/fakes.dart';
import '../support/screens.dart';
import '../support/tour.dart';

void main() {
  final words = lookupAppText(const Locale('en'));

  setUpAll(loadFonts);

  testWidgets('every step can be played by hand, and looks right', (
    tester,
  ) async {
    var done = 0;
    await showScreen(tester, TourScreen(firstTime: true, onDone: () => done++));
    await playTour(tester, words, (moment) async {
      expect(tester.takeException(), isNull, reason: moment);
      await expectPicture(moment);
    });
    expect(done, 0);
    await tester.ensureVisible(find.text(words.tourSetUp));
    await tester.tap(find.text(words.tourSetUp));
    expect(done, 1);
  });

  testWidgets('fits a small phone', (tester) async {
    for (final scale in [1.0, 2.0]) {
      await showScreen(
        tester,
        TourScreen(key: ValueKey(scale), firstTime: false, onDone: () {}),
        size: const Size(320, 568),
        textScale: scale,
      );
      await playTour(
        tester,
        words,
        (moment) async =>
            expect(tester.takeException(), isNull, reason: '$moment, $scale'),
      );
    }
  });

  testWidgets('the way in is easy to see', (tester) async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    final plan = ValueNotifier(const TestPlan());
    final language = Language(FakeHost());
    var opened = 0;
    await showScreen(
      tester,
      RoleScreen(
        sample: false,
        onChosen: (_) {},
        onTour: () => opened++,
        footer: AppFooter(language: language, plan: plan, onTools: () {}),
      ),
    );
    await expectPicture('way_in_role');
    await tester.tap(find.text(words.tourTake));
    await showScreen(
      tester,
      HomeScreen(
        role: PhoneRole.parent,
        plan: plan,
        language: language,
        onStart: () {},
        onPhones: () {},
        onChangeRole: () {},
        onTour: () => opened++,
        onTools: () {},
      ),
    );
    await expectPicture('way_in_home');
    await tester.tap(find.text(words.tourTake));
    expect(opened, 2);
  });

  testWidgets('a short slide springs back', (tester) async {
    await showScreen(tester, TourScreen(firstTime: true, onDone: () {}));
    await tester.tap(find.text(words.tourStart));
    await tester.pump(const Duration(seconds: 1));
    await tester.drag(find.text(words.tourPairHint), const Offset(0, -50));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text(words.tourPairTitle), findsOne);
  });

  testWidgets('back goes one step back, and stops the countdown', (
    tester,
  ) async {
    await showScreen(tester, TourScreen(firstTime: true, onDone: () {}));
    await tester.tap(find.text(words.tourStart));
    await tester.pump(const Duration(seconds: 1));
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.text(words.tourShowMe));
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text(words.tourNext));
      await tester.pump(const Duration(seconds: 1));
    }
    await tester.tap(find.text(words.tourShowMe));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text(words.tourCheckingTitle), findsOne);
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(seconds: 10));
    expect(find.text(words.tourLookTitle), findsOne);
  });

  test('the tour has no way to reach anything real', () {
    final reaches = RegExp(
      r'''(host|link|app|report)\.dart|/(night|pairing|tools)/|services|webrtc''',
    );
    for (final file in Directory('lib/tour').listSync().whereType<File>()) {
      final imports = file.readAsLinesSync().where(
        (line) => line.startsWith('import'),
      );
      expect(imports.where((line) => reaches.hasMatch(line)), [
        // Vibration for a tap, from Flutter itself.
        if (file.path.endsWith('tour_screen.dart'))
          "import 'package:flutter/services.dart';",
      ]);
    }
  });
}
