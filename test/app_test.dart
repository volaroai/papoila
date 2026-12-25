import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:night_test/app.dart';
import 'package:night_test/language.dart';
import 'package:night_test/night/settings.dart';
import 'package:night_test/pairing/paired_phones.dart';
import 'package:night_test/setup/model.dart';
import 'package:night_test/ui/buttons.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'support/fakes.dart';
import 'support/screens.dart';

void main() {
  late FakeHost host;

  setUpAll(loadFonts);

  Future<void> open(
    WidgetTester tester, {
    Map<String, Object> saved = const {},
    String phone = 'pt',
    PhoneRole? pairedAs,
    bool tourSeen = true,
  }) async {
    FlutterSecureStorage.setMockInitialValues({});
    if (pairedAs != null) {
      await PairedPhones().add(
        pairedAs,
        const KnownPhone(key: 'key', name: 'Pixel 10'),
      );
    }
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.withData({
          if (tourSeen) 'tourSeen': true,
          ...saved,
        });
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = designPhone;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.localesTestValue = [Locale(phone)];
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    host = FakeHost();
    final language = Language(host);
    await language.load();
    await tester.pumpWidget(NightApp(host: host, language: language));
    await tester.pumpAndSettle();
  }

  testWidgets('a new phone is asked its role, in its own language', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('No quarto do bebé'), findsOne);
    expect(host.calls, isEmpty, reason: 'nothing starts by itself');
  });

  testWidgets('the chosen language reaches the alarm, and can be undone', (
    tester,
  ) async {
    await open(tester);
    await tester.ensureVisible(find.text('Língua'));
    await tester.tap(find.text('Língua'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Français'));
    await tester.pumpAndSettle();
    expect(find.text('Avec moi'), findsOne);
    expect(host.language, 'fr');
    await tester.ensureVisible(find.text('Langue'));
    await tester.tap(find.text('Langue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Comme le téléphone'));
    await tester.pumpAndSettle();
    expect(find.text('Comigo'), findsOne);
    expect(host.language, isNull);
  });

  testWidgets('a paired phone opens ready for the evening', (tester) async {
    await open(
      tester,
      phone: 'de',
      saved: {'installed': true},
      pairedAs: PhoneRole.parent,
    );
    expect(find.text('This phone is with you'), findsOne);
    expect(find.text('Tonight’s check'), findsOne);
    expect(host.calls, isEmpty);
  });

  testWidgets('a pairing without keys, from before, is done again', (
    tester,
  ) async {
    await open(
      tester,
      phone: 'en',
      saved: {'role': 'parent', 'code': 'X', 'address': '192.168.1.2'},
    );
    expect(find.text('With me'), findsOne);
  });

  testWidgets('a phone can be forgotten, and then needs pairing', (
    tester,
  ) async {
    await open(
      tester,
      phone: 'en',
      saved: {'installed': true, 'seen.key': 0},
      pairedAs: PhoneRole.nursery,
    );
    await tester.tap(find.text('Paired phones'));
    await tester.pumpAndSettle();
    expect(find.text('Who can listen'), findsOne);
    expect(find.text('Test phone'), findsOne);
    await tester.tap(find.text('Pixel 10'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove access'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(AppButton, 'Remove'));
    await tester.pumpAndSettle();
    expect(find.text('Pixel 10'), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('In the nursery'), findsOne);
  });

  testWidgets('a new phone is offered the tour once, and can skip it', (
    tester,
  ) async {
    await open(tester, phone: 'en', tourSeen: false);
    expect(find.text('Start the tour'), findsOne);
    await tester.tap(find.text('Skip, set up now'));
    await tester.pumpAndSettle();
    expect(find.text('With me'), findsOne);
    expect(await Settings().tourSeen(), isTrue);

    // It can still be opened, and closes where it was opened.
    await tester.ensureVisible(find.text('Take the tour'));
    await tester.tap(find.text('Take the tour'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(find.text('With me'), findsOne);
  });

  testWidgets('a paired phone plays the whole tour, and nothing real starts', (
    tester,
  ) async {
    await open(
      tester,
      phone: 'en',
      saved: {'installed': true},
      pairedAs: PhoneRole.parent,
      tourSeen: false,
    );
    // Someone who already uses the app is not stopped on the way to the night.
    expect(find.text('This phone is with you'), findsOne);
    await tester.tap(find.text('Take the tour'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start the tour'));
    await tester.pump(const Duration(seconds: 1));
    for (final next in ['Next', 'Next', 'Next', 'See the morning']) {
      await tester.tap(find.text('Show me'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 6));
      await tester.tap(find.text(next));
      await tester.pump(const Duration(seconds: 1));
    }
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('This phone is with you'), findsOne);
    expect(host.calls, isEmpty);
  });
}
