import 'package:clock/clock.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:night_test/app.dart';
import 'package:night_test/language.dart';
import 'package:night_test/new_version.dart';
import 'package:night_test/night/settings.dart';
import 'package:night_test/pairing/paired_phones.dart';
import 'package:night_test/setup/model.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'support/fakes.dart';
import 'support/screens.dart';

void main() {
  late FakeHost host;
  late int asked;
  late String newest;

  Future<String> ask() async {
    asked++;
    return newest;
  }

  setUpAll(loadFonts);
  setUp(() {
    host = FakeHost();
    asked = 0;
    newest = 'v1.3.0';
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  NewVersions versions() =>
      NewVersions(host: host, settings: Settings(), askNewest: ask);

  test('a version is newer by its numbers, not its letters', () {
    expect(NewVersions.isNewer('1.10.0', than: '1.9.9'), isTrue);
    expect(NewVersions.isNewer('v2.0.0', than: '1.9.9'), isTrue);
    expect(NewVersions.isNewer('1.2.0', than: '1.2.0'), isFalse);
    expect(NewVersions.isNewer('1.1.9', than: '1.2.0'), isFalse);
    expect(NewVersions.isNewer('2.0.0-beta', than: '1.2.0'), isFalse);
    expect(NewVersions.isNewer('call 0800 123', than: '1.2.0'), isFalse);
  });

  test('nothing is sent before a yes, or after a no', () async {
    final news = versions();
    await news.load();
    expect(news.undecided, isTrue);
    await news.look();
    await news.choose(false);
    await news.look();
    expect(asked, 0);
    expect(news.undecided, isFalse);
  });

  test('it looks once a day, and remembers what it saw', () async {
    var now = DateTime(2027, 1, 10, 20);
    await withClock(Clock(() => now), () async {
      final news = versions();
      await news.load();
      await news.choose(true);
      expect(news.newer, '1.3.0');
      now = now.add(const Duration(hours: 23));
      await news.look();
      expect(asked, 1);

      final reopened = versions();
      await reopened.load();
      expect(reopened.newer, '1.3.0', reason: 'without asking again');
      expect(asked, 1);

      now = now.add(const Duration(hours: 2));
      await reopened.look();
      expect(asked, 2);
    });
  });

  test('the news is gone once it is installed', () async {
    final news = versions();
    await news.load();
    await news.choose(true);
    host.version = '1.3.0';
    final updated = versions();
    await updated.load();
    expect(updated.newer, isNull);
  });

  test('without internet nothing is shown', () async {
    final news = NewVersions(
      host: host,
      settings: Settings(),
      askNewest: () async => throw Exception('no internet'),
    );
    await news.load();
    await news.choose(true);
    expect(news.newer, isNull);
    expect(news.undecided, isFalse);
  });

  group('in the app', () {
    Future<void> open(
      WidgetTester tester, {
      AskNewest? askNewest,
      PhoneRole role = PhoneRole.parent,
    }) async {
      FlutterSecureStorage.setMockInitialValues({});
      await PairedPhones().add(
        role,
        const KnownPhone(key: 'key', name: 'Other phone'),
      );
      await Settings().isNewInstallation();
      await Settings().saveTourSeen();
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = designPhone;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.localesTestValue = [const Locale('pt')];
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final language = Language(host);
      await language.load();
      await tester.pumpWidget(
        NightApp(host: host, language: language, askNewest: askNewest),
      );
      await tester.pumpAndSettle();
    }

    Future<void> tap(WidgetTester tester, String text) async {
      await tester.ensureVisible(find.text(text));
      await tester.tap(find.text(text));
      await tester.pumpAndSettle();
    }

    testWidgets('a copy from a store never mentions it', (tester) async {
      await open(tester);
      expect(isDirectDownload, isFalse);
      expect(find.text('Queres saber de novas versões?'), findsNothing);
      expect(find.text('Novas versões'), findsNothing);
    });

    testWidgets('asks first, then says so and leads to the website', (
      tester,
    ) async {
      await open(tester, askNewest: ask);
      expect(asked, 0);
      await tap(tester, 'Sim, avisa-me');
      expect(find.text('Já saiu a versão 1.3.0'), findsOne);
      await tap(tester, 'Abrir a página de descarga');
      expect(host.calls, ['open https://papoila.volaro.ai/pt/#pt-home-get']);
    });

    testWidgets('a no can be changed later', (tester) async {
      await open(tester, askNewest: ask);
      await tap(tester, 'Não, não procures');
      expect(find.text('Queres saber de novas versões?'), findsNothing);
      await tap(tester, 'Novas versões');
      expect(find.text('Queres saber de novas versões?'), findsOne);
      expect(asked, 0);
    });

    testWidgets(
      'it looks when the app comes back, but not behind another page',
      (tester) async {
        Future<void> comeBack() async {
          for (final state in const [
            AppLifecycleState.inactive,
            AppLifecycleState.resumed,
          ]) {
            tester.binding.handleAppLifecycleStateChanged(state);
          }
          await tester.pumpAndSettle();
        }

        await Settings().saveWantsNewVersions(true);
        await open(tester, askNewest: ask, role: PhoneRole.nursery);
        expect(asked, 1);
        await Settings().saveLookedForVersionAt(DateTime(2020));
        await tap(tester, 'Telemóveis emparelhados');
        await comeBack();
        expect(asked, 1);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await comeBack();
        expect(asked, 2);
      },
    );
  });
}
