import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:night_test/crying.dart';
import 'package:night_test/host.dart';
import 'package:night_test/light.dart';
import 'package:night_test/night/nursery_session.dart';
import 'package:night_test/night/parent_session.dart';
import 'package:night_test/nursery/nursery_status.dart';
import 'package:night_test/parent/parent_status.dart';
import 'package:night_test/ui/listening_state.dart';

import '../support/fakes.dart';

void main() {
  late FakeHost host;
  setUp(() => host = FakeHost());

  group('parent phone', () {
    late FakeParentLink link;
    late ParentSession session;

    /// What the screen would say now, as it ages the last status itself.
    ListeningState shown() {
      final status = session.value;
      final since = status.sinceContact;
      return listeningState(
        sinceContact: since == null
            ? null
            : since + clock.now().difference(status.at),
        alarmAfter: status.alarmAfter,
      );
    }

    Future<void> connect() async {
      link = FakeParentLink(host);
      session = ParentSession(host: host, link: link);
      await session.connect();
    }

    testWidgets('is never listening before the nursery is heard', (
      tester,
    ) async {
      await connect();
      expect(session.value.sinceContact, isNull);
      expect(shown(), ListeningState.notListening);
      link.nursery = goodBeat;
      link.problem = 'microphone_silent';
      link.notifyListeners();
      expect(shown(), ListeningState.notListening, reason: 'not a good beat');
      await session.end();
    });

    testWidgets('goes from listening to checking to not listening', (
      tester,
    ) async {
      await connect();
      await session.begin(AlarmTimings.night);
      link.arrive();
      expect(shown(), ListeningState.listening);
      expect(session.value.battery, 82);
      await tester.pump(const Duration(seconds: 20));
      expect(shown(), ListeningState.checking);
      await tester.pump(const Duration(seconds: 26));
      expect(shown(), ListeningState.notListening);
      link.arrive();
      expect(shown(), ListeningState.listening);
      await session.end();
    });

    testWidgets('knows when its own Wi-Fi is the reason', (tester) async {
      link = FakeParentLink(host);
      var wifi = true;
      session = ParentSession(
        host: host,
        link: link,
        reachable: () async => wifi,
      );
      await session.connect();
      link.arrive();
      wifi = false;
      await tester.pump(const Duration(seconds: 46));
      expect(session.value.offline, isTrue);
      expect(shown(), ListeningState.notListening);
      wifi = true;
      await tester.pump(const Duration(seconds: 5));
      expect(session.value.offline, isFalse);
      expect(shown(), ListeningState.notListening, reason: 'not contact yet');
      await session.end();
    });

    testWidgets('a lost network of their own counts like any other silence', (
      tester,
    ) async {
      link = FakeParentLink(host);
      session = ParentSession(host: host, link: link, ownNetwork: () => true);
      await session.connect();
      await session.begin(AlarmTimings.night);
      link.arrive();
      expect(session.value.ownNetwork, isTrue);
      expect(shown(), ListeningState.listening);
      await tester.pump(const Duration(seconds: 46));
      expect(shown(), ListeningState.notListening);
      expect(host.calls, isNot(contains('stop')), reason: 'still armed');
      await tester.pump(const Duration(seconds: 139));
      expect(session.value.alarmRinging, isTrue);
      await session.end();
    });

    testWidgets('makes no sound and arms no alarm until the night begins', (
      tester,
    ) async {
      await connect();
      link.arrive();
      expect(link.muted, isTrue);
      expect(host.calls, isEmpty);
      await session.begin(AlarmTimings.quickCheck);
      expect(link.muted, isFalse);
      expect(host.calls, ['startParent 20']);
      await session.end();
      expect(host.calls.last, 'stop');
    });

    testWidgets('shows a ringing alarm until it is silenced', (tester) async {
      await connect();
      await session.begin(AlarmTimings.night);
      link.arrive();
      await tester.pump(const Duration(seconds: 46));
      host.raised.add({'e': 'app_alarm'});
      await tester.pump();
      expect(session.value.alarmRinging, isTrue);
      session.silenceAlarm();
      host.raised.add({'e': 'alarm_silenced', 'cause': 'parent'});
      await tester.pump();
      expect(host.calls, contains('acknowledge'));
      expect(session.value.alarmRinging, isFalse);
      expect(shown(), ListeningState.notListening, reason: 'only silenced');
      await session.end();
    });

    testWidgets('the backup alarm counts as ringing once it is due', (
      tester,
    ) async {
      await connect();
      await session.begin(AlarmTimings.night);
      link.arrive();
      await tester.pump(const Duration(seconds: 185));
      expect(session.value.alarmRinging, isTrue);
      await session.end();
    });

    testWidgets('a picture is live only while new frames arrive', (
      tester,
    ) async {
      await connect();
      link.arrive();
      session.watch(true);
      link.frames = 40;
      await tester.pump(const Duration(milliseconds: 500));
      expect(session.value.sinceFrame, isNull, reason: 'may be an old one');
      link.frames = 41;
      await tester.pump(const Duration(milliseconds: 500));
      expect(session.value.sinceFrame, Duration.zero);
      await tester.pump(const Duration(seconds: 3));
      expect(session.value.sinceFrame, const Duration(seconds: 3));
      session.watch(false);
      await session.end();
    });

    testWidgets('offers only what the nursery phone can do', (tester) async {
      await connect();
      link.arrive();
      expect(session.value.abilities, isEmpty);
      link.describe(const NurseryState(camera: CameraChoice.rear));
      expect(session.value.abilities, {ParentAbility.switchCamera});
      link.describe(
        const NurseryState(camera: CameraChoice.rear, flashLevels: 1),
      );
      expect(session.value.abilities, {
        ParentAbility.switchCamera,
        ParentAbility.nightLight,
      });
      expect(session.value.nightLightLevel, isNull, reason: 'cannot dim');
      expect(session.value.nightLightFlash, isNull, reason: 'only the flash');
      link.describe(
        const NurseryState(
          camera: CameraChoice.front,
          flashLevels: 1,
          canBoost: true,
          nightBoost: true,
        ),
      );
      expect(session.value.abilities, contains(ParentAbility.nightBoost));
      expect(session.value.nightBoost, isTrue);
      expect(session.value.nightLightFlash, isFalse, reason: 'the screen');
      expect(session.value.nightLightLevel, isNotNull);
      await session.end();
    });

    testWidgets('crying is told apart, and changes nothing else', (
      tester,
    ) async {
      await connect();
      link.arrive({'db': -30.0, 'crying': true});
      expect(session.value.cryWatch, CryWatch.off, reason: 'not asked for');
      expect(session.value.cryingSince, isNull);
      session.spotCrying(true);
      expect(link.spotCrying, isTrue);
      expect(session.value.cryWatch, CryWatch.starting);
      await tester.pump(const Duration(seconds: 5));
      link.arrive({'db': -30.0, 'crying': true});
      expect(session.value.cryWatch, CryWatch.on);
      expect(session.value.cryingSince, isNotNull);
      final loudSince = session.value.loudSince;
      expect(loudSince, isNotNull);
      await tester.pump(const Duration(seconds: 5));
      link.arrive({'db': -30.0, 'crying': false});
      expect(session.value.loudSince, loudSince);
      await tester.pump(const Duration(seconds: 46));
      expect(session.value.cryingSince, isNull, reason: 'contact is lost');
      await session.end();
    });

    testWidgets('knows how many listen, and when it was removed', (
      tester,
    ) async {
      await connect();
      await session.begin(AlarmTimings.night);
      link.arrive({'listening': 2});
      expect(session.value.listeningPhones, 2);
      link.problem = 'not_paired';
      await tester.pump(const Duration(seconds: 46));
      expect(session.value.removed, isTrue);
      expect(shown(), ListeningState.notListening);
      await session.end();
    });

    testWidgets('an alarm that cannot ring is not ready', (tester) async {
      host.answers = {'Notifications allowed': false};
      await connect();
      link.arrive();
      expect(session.value.alarmReady, isFalse);
      host.answers = {'Notifications allowed': true};
      await tester.pump(const Duration(seconds: 6));
      expect(session.value.alarmReady, isTrue);
      await session.end();
    });
  });

  group('nursery phone', () {
    late FakeNurseryLink link;
    late NurserySession session;
    NurseryHealth health() => session.value.healthAt(clock.now());

    Future<void> start({CameraChoice camera = CameraChoice.rear}) async {
      link = FakeNurseryLink(host, camera: camera);
      session = NurserySession(host: host, link: link);
      await session.start();
    }

    testWidgets('says no contact until a parent phone answers', (tester) async {
      await start();
      expect(health(), NurseryHealth.noContact);
      link.beatNow(db: null, heard: false);
      expect(health(), NurseryHealth.noContact);
      link.beatNow();
      expect(health(), NurseryHealth.listening);
      await tester.pump(const Duration(seconds: 50));
      link.beatNow(heard: false);
      expect(health(), NurseryHealth.noContact);
      await session.stop();
      expect(host.calls, ['startNursery true', 'stop']);
    });

    testWidgets('counts the phones that hear the room now', (tester) async {
      await start();
      link.heardAt['tablet'] = clock.now();
      link.beatNow();
      expect(session.value.phones, 2);
      await tester.pump(const Duration(seconds: 20));
      link.beatNow();
      expect(session.value.phones, 1, reason: 'one stopped answering');
      expect(health(), NurseryHealth.listening);
      await session.stop();
    });

    testWidgets('a dead microphone is not listening', (tester) async {
      await start();
      link.beatNow();
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(seconds: 5));
        link.beatNow(db: -120);
      }
      expect(health(), NurseryHealth.microphoneStopped);
      await session.stop();
    });

    testWidgets('a stopped camera is said, one never wanted is not', (
      tester,
    ) async {
      await start();
      link.cameraRunning = false;
      link.beatNow();
      expect(session.value.camera, NurseryCamera.stopped);
      await session.stop();
      await start(camera: CameraChoice.off);
      link.cameraRunning = false;
      link.beatNow();
      expect(session.value.camera, NurseryCamera.off);
      await session.stop();
    });

    testWidgets('passes on the light and the camera', (tester) async {
      await start(camera: CameraChoice.front);
      session
        ..setLight(const NurseryLight.gentle(LightSource.redScreen))
        ..setLight(const NurseryLight.gentle(LightSource.flash))
        ..setCameraSide(CameraSide.front)
        ..setCameraSide(CameraSide.rear);
      expect(link.asked, [
        'light true red',
        'light true flash',
        'switchCamera',
      ]);
      await session.stop();
    });
  });
}
