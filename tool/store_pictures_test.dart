// Draws the phone screenshots for Google Play from the app's own screens, so
// that the store never shows something the app doesn't:
//
//     flutter test tool/store_pictures_test.dart --update-goldens
//
// They go to fastlane/metadata/android/<language>/images/phoneScreenshots/.
// Draw them on Linux, like the other pictures, and look at each one.
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:papoila/crying.dart';
import 'package:papoila/l10n/app_text.dart';
import 'package:papoila/parent/morning_screen.dart';
import 'package:papoila/parent/parent_screen.dart';
import 'package:papoila/parent/parent_status.dart';
import 'package:papoila/parent/preview.dart' show sampleNight;
import 'package:papoila/setup/code_screen.dart';
import 'package:papoila/setup/model.dart';
import 'package:papoila/setup/sample_services.dart';
import 'package:papoila/ui/theme.dart';

import '../test/support/screens.dart';

/// Looks to the screen like the real thing, so that it carries no "preview" bar.
class _Desk extends SampleSetupServices {
  @override
  bool get isSample => false;

  @override
  Future<PairingCode> createPairingCode() async => PairingCode(
    payload: SampleSetupServices.codePayload,
    expiresAt: DateTime.now().add(const Duration(minutes: 10)),
    // Only takes the sample note off the picture. Nothing is paired.
    trust: PairingTrust.values.firstWhere((t) => t != PairingTrust.sample),
  );

  @override
  Future<String?> wifiAddress() async => '192.168.1.7';
}

class _Controls implements ParentControls {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

const _words = {
  'en-US': [
    'Hear the room from your own phone',
    'See when it sounds like crying',
    'Look in, and turn on a soft light',
    'An alarm when the phones lose contact',
    'Pair the phones once, with a code',
    'In the morning, see how the night went',
  ],
  'pt-PT': [
    'Ouve o quarto no teu telemóvel',
    'Vê quando parece choro',
    'Espreita e acende uma luz suave',
    'Um alarme quando se perde o contacto',
    'Emparelha uma só vez, com um código',
    'De manhã, vê como correu a noite',
  ],
  'fr-FR': [
    'Écoutez la chambre sur votre téléphone',
    'Voyez quand on dirait des pleurs',
    'Regardez, et allumez une lumière douce',
    'Une alarme quand le contact est perdu',
    'Associez une seule fois, avec un code',
    'Le matin, voyez comment s’est passée la nuit',
  ],
};

final _at = DateTime(2026, 12, 24, 3, 12, 41);

ParentStatus _status({int sinceContact = 1}) => ParentStatus(
  // Only what the real app offers. ParentAbility.values also holds what isn't
  // built yet, and Google Play must never show that.
  abilities: {
    ParentAbility.nightLight,
    ParentAbility.switchCamera,
    ParentAbility.nightBoost,
  },
  at: _at,
  sinceContact: Duration(seconds: sinceContact),
  sinceFrame: Duration.zero,
  level: .7,
  cryWatch: CryWatch.on,
  battery: 82,
  charging: true,
  network: Network.homeWifi,
  alarmReady: true,
  alarmTestedAt: DateTime(2026, 12, 23, 21, 2),
);

const _screen = Size(390, 844);

/// The screen at the size it was designed for, under one line of words.
class _Card extends StatelessWidget {
  const _Card(this.words, this.screen);

  final String words;
  final Widget screen;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return ColoredBox(
      color: AppColors.dayInk,
      child: Column(
        children: [
          SizedBox(
            height: 112,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
              child: Center(
                child: Text(
                  words,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: appFont,
                    fontSize: 27,
                    height: 1.12,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFFFBE3DE),
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 18),
              child: FittedBox(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(36),
                  child: SizedBox.fromSize(
                    size: _screen,
                    child: MediaQuery(
                      data: media.copyWith(
                        size: _screen,
                        padding: const EdgeInsets.only(top: 24, bottom: 12),
                      ),
                      child: screen,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

void main() {
  late ByteData picture;

  setUpAll(() async {
    await loadFonts();
    picture = ByteData.sublistView(
      File('test/support/sample_picture.png').readAsBytesSync(),
    );
  });

  for (final MapEntry(key: store, value: words) in _words.entries) {
    testWidgets('store pictures in $store', (tester) async {
      final image = Image.memory(
        Uint8List.sublistView(picture),
        fit: BoxFit.cover,
      );
      Widget parent(ParentStatus status) => ParentScreen(
        status: ValueNotifier(status),
        controls: _Controls(),
        picture: image,
      );
      final loud = _status().copyWith(
        loudSince: () => _at.subtract(const Duration(seconds: 13)),
        cryingSince: () => _at.subtract(const Duration(seconds: 8)),
      );
      final screens = <Widget>[
        parent(_status()),
        parent(loud),
        parent(_status()),
        parent(
          _status(sinceContact: 48)
              .copyWith(charging: false, battery: 4, alarmRinging: true),
        ),
        CodeScreen(services: _Desk(), forNursery: true, onDone: () {}),
        MorningScreen(
          night: sampleNight(DateTime(2026, 12, 23, 21, 4)),
          onDone: () {},
        ),
      ];
      final locale = Locale(store.substring(0, 2));
      for (var i = 0; i < screens.length; i++) {
        // Nothing of the screen before may stay behind.
        await tester.pumpWidget(const SizedBox());
        await showScreen(
          tester,
          _Card(words[i], screens[i]),
          size: const Size(360, 640),
          locale: locale,
        );
        // Three pixels to a point: 1080 by 1920, which Google Play asks for.
        tester.view.devicePixelRatio = 3;
        tester.view.physicalSize = const Size(1080, 1920);
        await tester.pump();
        if (i == 2) {
          final text = lookupAppText(locale);
          await tester.tap(find.text(text.parentLook));
          await tester.pump(const Duration(seconds: 1));
        }
        await tester.runAsync(
          () => precacheImage(image.image, tester.element(find.byType(_Card))),
        );
        await tester.pump(const Duration(milliseconds: 600));
        expect(tester.takeException(), isNull);
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(
            '../fastlane/metadata/android/$store/images/phoneScreenshots/${i + 1}_$store.png',
          ),
        );
      }
    });
  }
}
