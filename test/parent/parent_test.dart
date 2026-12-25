import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:night_test/crying.dart';
import 'package:night_test/parent/lock_screen.dart';
import 'package:night_test/parent/morning_screen.dart';
import 'package:night_test/parent/night_summary.dart';
import 'package:night_test/parent/parent_screen.dart';
import 'package:night_test/parent/parent_status.dart';
import 'package:night_test/parent/parent_views.dart';
import 'package:night_test/parent/preview.dart' show sampleNight;
import 'package:night_test/ui/buttons.dart';
import 'package:night_test/ui/listening_circle.dart';
import 'package:night_test/ui/theme.dart';

import '../support/screens.dart';

class _Controls implements ParentControls {
  final calls = <String>[];

  @override
  void hush(Duration time) => calls.add('hush ${time.inMinutes}');
  @override
  void reconnect() => calls.add('reconnect');
  @override
  void setNightBoost(bool on) => calls.add('nightBoost $on');
  @override
  void setNightLightLevel(double level) {}

  @override
  void switchCamera() {}

  @override
  void spotCrying(bool on) => calls.add('spotCrying $on');
  @override
  void setNightLightFlash(bool flash) => calls.add('flash $flash');
  @override
  void setNightLight(bool on) => calls.add('nightLight $on');
  @override
  void setWhiteNoise(bool on) => calls.add('whiteNoise $on');
  @override
  void silenceAlarm() => calls.add('silenceAlarm');
  @override
  void stop() => calls.add('stop');
  @override
  void talk(bool on) => calls.add('talk $on');
  @override
  void watch(bool on) => calls.add('watch $on');
}

final _night = DateTime(2026, 12, 24, 3, 12, 41);

ParentStatus _status({int? sinceContact = 1}) => ParentStatus(
  abilities: ParentAbility.values.toSet(),
  at: _night,
  sinceContact: sinceContact == null ? null : Duration(seconds: sinceContact),
  sinceFrame: Duration.zero,
  level: .7,
  cryWatch: CryWatch.on,
  battery: 82,
  charging: true,
  network: Network.homeWifi,
  alarmReady: true,
  alarmTestedAt: DateTime(2026, 12, 23, 21, 2),
);

final _unplugged = _status().copyWith(
  charging: false,
  battery: 34,
  unpluggedAt: () => DateTime(2026, 12, 24, 0, 47),
  batteryLeft: () => const Duration(hours: 2),
);
final _lost = _status(sinceContact: 48)
    .copyWith(charging: false, battery: 4, alarmRinging: true);
final _loud = _status().copyWith(
  loudSince: () => _night.subtract(const Duration(seconds: 13)),
);

final _crying = _loud.copyWith(
  cryingSince: () => _night.subtract(const Duration(seconds: 8)),
);

void main() {
  late ByteData picture;
  late _Controls controls;
  late ValueNotifier<ParentStatus> status;

  setUpAll(() async {
    await loadFonts();
    picture = ByteData.sublistView(
      File('test/support/sample_picture.png').readAsBytesSync(),
    );
  });
  setUp(() => controls = _Controls());

  Future<void> show(
    WidgetTester tester,
    ParentStatus first, {
    Size size = designPhone,
    double textScale = 1,
  }) async {
    status = ValueNotifier(first);
    final image = Image.memory(
      Uint8List.sublistView(picture),
      fit: BoxFit.cover,
    );
    await showScreen(
      tester,
      ParentScreen(status: status, controls: controls, picture: image),
      size: size,
      textScale: textScale,
    );
    await tester.runAsync(
      () =>
          precacheImage(image.image, tester.element(find.byType(ParentScreen))),
    );
    await tester.pump();
  }

  Finder yellow() => find.byWidgetPredicate(
    (w) => w is Scaffold && w.backgroundColor == AppColors.lostContact,
  );

  group('pictures', () {
    final screens = <String, ParentStatus>{
      'quiet': _status(),
      'loud': _loud,
      'loud_crying': _crying,
      'checking': _status(sinceContact: 11),
      'lost_ringing': _lost,
      'lost_silenced': _lost.copyWith(alarmRinging: false),
      'unplugged': _unplugged,
      'camera_stopped': _status().copyWith(cameraRunning: false),
    };
    for (final MapEntry(key: name, value: status) in screens.entries) {
      testWidgets(name, (tester) async {
        await show(tester, status);
        await expectPicture(name);
      });
    }

    testWidgets('quiet_together', (tester) async {
      // As the app looks today, with two phones listening.
      await showScreen(
        tester,
        ParentScreen(
          status: ValueNotifier(
            ParentStatus(
              at: DateTime(2026, 12, 24, 3, 12),
              sinceContact: const Duration(seconds: 2),
              cryWatch: CryWatch.on,
              battery: 82,
              charging: true,
              network: Network.direct,
              alarmReady: true,
              listeningPhones: 2,
            ),
          ),
          controls: controls,
          picture: const SizedBox(),
          onPhones: () {},
        ),
      );
      expect(find.text('2 listening'), findsOne);
      await expectPicture('quiet_together');
    });

    for (final (name, first) in [
      ('look', _status()),
      ('look_loud', _loud),
      ('look_no_picture', _status().copyWith(sinceFrame: () => null)),
      (
        'look_bright',
        _status().copyWith(
          nightBoost: true,
          nightLight: true,
          nightLightFlash: false,
        ),
      ),
    ]) {
      testWidgets(name, (tester) async {
        await show(tester, first);
        await tester.tap(find.text('Look'));
        await tester.pump(const Duration(seconds: 1));
        status.value = first.copyWith();
        await tester.pump(const Duration(milliseconds: 300));
        await expectPicture(name);
      });
    }

    testWidgets('lock screen', (tester) async {
      await showScreen(
        tester,
        ColoredBox(
          color: const Color(0xFF0B0506),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: 16,
              children: [
                for (final status in [
                  _status(),
                  _crying,
                  _status(sinceContact: 12),
                  _lost,
                ])
                  Material(
                    type: MaterialType.transparency,
                    child: LockScreenCard(status: status),
                  ),
              ],
            ),
          ),
        ),
      );
      await expectPicture('lock_screen');
    });

    final start = DateTime(2026, 12, 23, 21, 4);
    for (final (name, night) in [
      ('morning', sampleNight(start)),
      (
        'morning_bad',
        NightSummary(
          start: start,
          end: start.add(const Duration(hours: 9)),
          gaps: [
            NightSpan(
              start.add(const Duration(hours: 2)),
              const Duration(minutes: 48),
            ),
            NightSpan(
              start.add(const Duration(hours: 5)),
              const Duration(seconds: 30),
            ),
          ],
        ),
      ),
    ]) {
      testWidgets(name, (tester) async {
        await showScreen(tester, MorningScreen(night: night, onDone: () {}));
        await expectPicture(name);
      });
    }
  });

  group('fits', () {
    for (final (name, size, scale) in [
      ('a small phone', const Size(320, 568), 1.0),
      ('large text', designPhone, 2.0),
      ('a small phone with large text', const Size(320, 568), 2.0),
      ('a phone on its side', const Size(844, 390), 1.0),
      ('a tablet', const Size(820, 1180), 1.0),
    ]) {
      testWidgets(name, (tester) async {
        for (final first in [
          _status(),
          _loud,
          _crying,
          _status().copyWith(cryingSince: () => _night),
          _status(sinceContact: 15),
          _lost,
          _unplugged,
        ]) {
          // Any overflow fails the test by itself.
          await show(tester, first, size: size, textScale: scale);
        }
        await show(tester, _status(), size: size, textScale: scale);
        await tester.ensureVisible(find.text('Look'));
        await tester.tap(find.text('Look'));
        await tester.pump(const Duration(seconds: 1));
        expect(find.byType(LookView), findsOne);
        await showScreen(
          tester,
          MorningScreen(night: sampleNight(_night), onDone: () {}),
          size: size,
          textScale: scale,
        );
      });
    }
  });

  testWidgets('a frozen monitor turns yellow by itself', (tester) async {
    await show(tester, _status());
    expect(find.text('Listening'), findsOne);
    await tester.pump(const Duration(seconds: 11));
    expect(find.byType(ListeningCircle), findsNothing);
    expect(find.text('Checking'), findsOne);
    await tester.pump(const Duration(seconds: 34));
    expect(find.byType(LostView), findsOne);
    expect(find.byType(ListeningCircle), findsNothing);
  });

  testWidgets('yellow appears only without contact', (tester) async {
    bool usesYellow() => tester.allWidgets.any(
      (w) =>
          w is CheckingRing ||
          w is LostView ||
          (w is Text && w.style?.color == AppColors.lostContact),
    );
    for (final first in [
      _status(),
      _loud,
      _unplugged,
      _status().copyWith(cameraRunning: false),
    ]) {
      await show(tester, first);
      expect(usesYellow(), isFalse);
      expect(yellow(), findsNothing);
    }
    // Losing contact outranks every other problem.
    for (final first in [_loud, _unplugged]) {
      await show(
        tester,
        first.copyWith(sinceContact: () => const Duration(seconds: 20)),
      );
      expect(find.byType(CheckingView), findsOne);
    }
  });

  testWidgets('never having had contact is not listening', (tester) async {
    await show(tester, _status(sinceContact: null));
    expect(find.byType(LostView), findsOne);
    expect(find.textContaining('no contact yet'), findsOne);
  });

  testWidgets('a frozen picture disappears, and the sound state stays', (
    tester,
  ) async {
    await show(tester, _status());
    await tester.tap(find.text('Look'));
    await tester.pump();
    expect(controls.calls, ['watch true']);
    expect(find.byType(Image), findsOne);
    await tester.pump(const Duration(seconds: 3));
    expect(find.byType(Image), findsNothing);
    expect(find.textContaining('Live'), findsNothing);
    expect(find.text('Listening'), findsOne);
    // And losing contact leaves the video altogether.
    await tester.pump(const Duration(seconds: 10));
    expect(find.byType(CheckingView), findsOne);
    expect(controls.calls, ['watch true', 'watch false']);
  });

  void goThrough(WidgetTester tester, List<AppLifecycleState> states) =>
      states.forEach(tester.binding.handleAppLifecycleStateChanged);
  const closing = [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
  ];
  const opening = [
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ];

  testWidgets('the picture pauses while the app is closed, and nothing else', (
    tester,
  ) async {
    await show(tester, _status());
    goThrough(tester, closing);
    goThrough(tester, opening);
    expect(controls.calls, isEmpty, reason: 'nobody was looking');

    await tester.tap(find.text('Look'));
    await tester.pump();
    goThrough(tester, [AppLifecycleState.inactive, AppLifecycleState.resumed]);
    expect(controls.calls, ['watch true'], reason: 'only the notifications');

    goThrough(tester, closing);
    expect(controls.calls, ['watch true', 'watch false']);
    goThrough(tester, opening);
    await tester.pump();
    expect(controls.calls, ['watch true', 'watch false', 'watch true']);
    expect(find.byType(LookView), findsOne);
  });

  testWidgets('contact lost with the app closed does not wait for it', (
    tester,
  ) async {
    await show(tester, _status());
    await tester.tap(find.text('Look'));
    await tester.pump();
    goThrough(tester, closing);
    // The clock behind the screen runs on, though nothing is drawn.
    await tester.pump(const Duration(seconds: 13));
    goThrough(tester, opening);
    await tester.pump();
    expect(find.byType(CheckingView), findsOne);
    expect(controls.calls.last, 'watch false');
  });

  testWidgets('dismissed warnings come back when they should', (tester) async {
    await show(tester, _unplugged);
    await tester.tap(find.textContaining('remind me'));
    await tester.pump();
    expect(find.byType(QuietView), findsOne);
    expect(find.text('Unplugged'), findsOne);

    // Plugged in, then unplugged again.
    status.value = _status();
    await tester.pump();
    status.value = _unplugged;
    await tester.pump();
    expect(find.byType(WarningView), findsOne);

    // Left unplugged for the half hour.
    await tester.tap(find.textContaining('remind me'));
    for (var i = 0; i < 31 * 12; i++) {
      await tester.pump(const Duration(seconds: 5));
      status.value = _unplugged.copyWith(
        at: _night.add(Duration(seconds: 5 * i)),
      );
    }
    await tester.pump();
    expect(find.byType(WarningView), findsOne);
  });

  testWidgets('talking stops when the screen changes under the thumb', (
    tester,
  ) async {
    await show(tester, _status());
    final thumb = await tester.startGesture(
      tester.getCenter(find.text('Hold to talk')),
    );
    await tester.pump();
    expect(controls.calls, ['talk true']);
    expect(find.text('Talking'), findsOne);
    status.value = _status(sinceContact: 20);
    await tester.pump();
    expect(controls.calls, ['talk true', 'talk false']);
    await thumb.up();
  });

  testWidgets('time nobody was listening is never called quiet', (
    tester,
  ) async {
    final night = NightSummary(
      start: _night,
      end: _night.add(const Duration(hours: 8)),
      gaps: [NightSpan(_night, const Duration(hours: 2))],
    );
    await showScreen(tester, MorningScreen(night: night, onDone: () {}));
    expect(find.text('Not heard for 2 hours'), findsOne);
    expect(find.textContaining('uiet'), findsNothing);
  });

  testWidgets('crying is a label, and never hides that it is loud', (
    tester,
  ) async {
    await show(tester, _crying);
    expect(find.text('Loud in the room'), findsOne);
    expect(find.text('Sounds like crying'), findsOne);
    // Too faint to be loud, but noticed: not called quiet either.
    status.value = _status().copyWith(cryingSince: () => _night);
    await tester.pump();
    expect(find.text('Listening'), findsOne);
    expect(find.text('Sounds like crying'), findsOne);
    expect(find.textContaining('quiet'), findsNothing);
  });

  testWidgets('the crying label says when it does not work', (tester) async {
    await show(tester, _status());
    await tester.tap(find.text('Crying label: on'));
    expect(controls.calls, ['spotCrying false']);
    status.value = _status().copyWith(cryWatch: CryWatch.off);
    await tester.pump();
    await tester.tap(find.text('Crying label: off'));
    expect(controls.calls.last, 'spotCrying true');
    status.value = _status().copyWith(cryWatch: CryWatch.notWorking);
    await tester.pump();
    expect(find.text('Crying label: not working'), findsOne);
  });

  testWidgets('the morning claims no crying only if it was judged', (
    tester,
  ) async {
    NightSummary night(List<NightSpan>? crying) => NightSummary(
      start: _night,
      end: _night.add(const Duration(hours: 8)),
      crying: crying,
    );
    Future<void> open(List<NightSpan>? crying) =>
        showScreen(tester, MorningScreen(night: night(crying), onDone: () {}));
    await open(null);
    expect(find.textContaining('rying'), findsNothing);
    await open(const []);
    expect(find.text('No crying noticed'), findsOne);
    expect(find.textContaining('can miss crying'), findsOne);
    await open([NightSpan(_night, const Duration(minutes: 5))]);
    expect(find.text('Sounded like crying once'), findsOne);
  });

  testWidgets('silencing the alarm leaves the screen yellow', (tester) async {
    await show(tester, _lost);
    expect(find.byType(HoldButton), findsNothing);
    await tester.tap(find.textContaining('stop the sound'));
    expect(controls.calls, ['silenceAlarm']);
    status.value = _lost.copyWith(alarmRinging: false);
    await tester.pump();
    expect(find.byType(LostView), findsOne);
    expect(find.text('The alarm sound is off'), findsOne);
    expect(find.byType(HoldButton), findsOne);
  });
}
