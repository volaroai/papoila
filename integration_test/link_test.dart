import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:night_test/host.dart';
import 'package:night_test/light.dart';
import 'package:night_test/link.dart';
import 'package:night_test/night/real_setup.dart';
import 'package:night_test/night/settings.dart';
import 'package:night_test/pairing/noise.dart';
import 'package:night_test/pairing/paired_phones.dart';
import 'package:night_test/pairing/secure_link.dart';
import 'package:night_test/setup/model.dart';

/// Runs both ends of the real WebRTC link on one device, with no camera.
/// Needs a microphone that hears something: flutter test integration_test
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  ParentLink calling(NoiseKey nursery, NoiseKey own, Host host) => ParentLink(
    host: host,
    key: own,
    nurseryKey: phoneKeyText(nursery.public),
    // As after a night in which the router moved the nursery phone.
    places: () => Stream.fromIterable(['127.0.0.9', '127.0.0.1']),
  );

  testWidgets('connects, notices the nursery die, and recovers', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final nurseryHost = RecordingHost();
      final parentHost = RecordingHost();
      final nurseryKey = await NoiseKey.generate();
      final parentKey = await NoiseKey.generate();
      NurseryLink nursery() => NurseryLink(
        host: nurseryHost,
        key: nurseryKey,
        knows: (key) => key == phoneKeyText(parentKey.public),
        camera: CameraChoice.off,
      );

      var nurseryLink = nursery();
      await nurseryLink.start();
      final parent = calling(nurseryKey, parentKey, parentHost);
      await parent.start();
      await parentHost.waitForBeats(3);
      expect(parent.nurseryState?.camera, CameraChoice.off);

      await nurseryLink.stop();
      // A beat may already be on its way.
      await Future<void>.delayed(const Duration(seconds: 6));
      final before = parentHost.beats;
      await Future<void>.delayed(const Duration(seconds: 12));
      expect(parentHost.beats, before);

      nurseryLink = nursery();
      await nurseryLink.start();
      await parentHost.waitForBeats(before + 2);

      // The nursery phone is the witness for a dead parent, so it must keep
      // hearing the room after the parent has gone.
      await parent.stop();
      await Future<void>.delayed(const Duration(seconds: 12));
      nurseryHost.levels.clear();
      await Future<void>.delayed(const Duration(seconds: 20));
      expect(nurseryHost.levels.nonNulls.length, greaterThanOrEqualTo(3));
      await nurseryLink.stop();
    });
  }, timeout: const Timeout(Duration(minutes: 3)));

  testWidgets('each parent phone listens on its own', (tester) async {
    await tester.runAsync(() async {
      final nurseryHost = RecordingHost();
      final nurseryKey = await NoiseKey.generate();
      final keys = [
        for (var i = 0; i < mostListeners + 2; i++) await NoiseKey.generate(),
      ];
      final hosts = [for (final _ in keys) RecordingHost()];
      final known = {
        for (final key in keys.take(mostListeners + 1))
          phoneKeyText(key.public),
      };
      final nursery = NurseryLink(
        host: nurseryHost,
        key: nurseryKey,
        knows: known.contains,
        camera: CameraChoice.off,
      );
      await nursery.start();
      final parents = [
        for (final (i, key) in keys.indexed) calling(nurseryKey, key, hosts[i]),
      ];
      final listeners = parents.take(mostListeners).toList();
      final extra = parents[mostListeners], stranger = parents.last;

      // Everyone hears the room, and one too many is told so.
      for (final parent in listeners) {
        await parent.start();
      }
      for (final host in hosts.take(mostListeners)) {
        await host.waitForBeats(2);
      }
      expect(nursery.connected, hasLength(mostListeners));
      await extra.start();
      await stranger.start();
      await Future<void>.delayed(const Duration(seconds: 6));
      expect(extra.problem, 'busy');
      expect(stranger.problem, 'not_paired');
      expect(stranger.remote, isNull);
      expect(listeners.map((it) => it.problem), everyElement(isNull));
      expect(listeners.first.nursery['listening'], mostListeners);

      // One stops, one is removed. The others never miss a heartbeat.
      final counts = [for (final host in hosts) host.beats];
      await listeners[0].stop();
      final removed = phoneKeyText(keys[1].public);
      known.remove(removed);
      await nursery.cutOff(removed);
      expect(nursery.connected, isNot(contains(removed)));
      await Future<void>.delayed(const Duration(seconds: 21));
      for (final i in [0, 1]) {
        expect(hosts[i].beats, lessThanOrEqualTo(counts[i] + 1));
      }
      for (final i in [2, 3]) {
        expect(hosts[i].beats, greaterThanOrEqualTo(counts[i] + 4));
      }
      expect(listeners[1].problem, 'not_paired');
      expect(listeners.skip(2).map((it) => it.problem), everyElement(isNull));

      // The place of the one that stopped is free again.
      await hosts[mostListeners].waitForBeats(1);
      expect(nurseryHost.levels.last, isNotNull);
      await Future.wait([for (final parent in parents) parent.stop()]);
      await nursery.stop();
    });
  }, timeout: const Timeout(Duration(minutes: 3)));

  testWidgets('one scan pairs, and later evenings need none', (tester) async {
    await tester.runAsync(() async {
      FlutterSecureStorage.setMockInitialValues({});
      final parentHost = RecordingHost();
      RealSetupServices phone(Host host) => RealSetupServices(
        host: host,
        settings: Settings(),
        phones: PairedPhones(),
      );
      final nursery = phone(RecordingHost());
      final parent = phone(parentHost);

      final code = await nursery.createPairingCode();
      final scanned = await parent.redeemCode(code.payload);
      expect((scanned as ScanPaired).phone.name, 'Test phone');
      expect((await nursery.watchPairing(code).first).name, 'Test phone');
      await nursery.acceptPhone();
      await parentHost.waitForBeats(1);
      await parent.release();
      await nursery.release();

      await nursery.startNursery();
      await parent.connectParent();
      await parentHost.waitForBeats(3);

      await nursery
          .family(PhoneRole.nursery, onLeft: () async {})
          .removePhone(nursery.phones.others.single.key);
      await Future<void>.delayed(const Duration(seconds: 20));
      expect(parent.parent!.link.problem, 'not_paired');
      await parent.release();
      await nursery.release();
    });
  }, timeout: const Timeout(Duration(minutes: 2)));
}

class RecordingHost implements Host {
  int beats = 0;
  final levels = <num?>[];

  Future<void> waitForBeats(int count) async {
    final deadline = DateTime.now().add(const Duration(seconds: 40));
    while (beats < count) {
      if (DateTime.now().isAfter(deadline)) {
        fail('Only $beats of $count heartbeats arrived');
      }
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
  }

  @override
  Future<void> beat() async => beats++;

  @override
  Future<void> log(String event, [Map<String, dynamic> data = const {}]) async {
    // ignore: avoid_print
    print('$event $data');
    if (event == 'nursery_beat') levels.add(data['db'] as num?);
  }

  @override
  Future<Map<String, dynamic>> battery() async => {
    'level': 100,
    'charging': true,
  };

  @override
  Future<String> phoneName() async => 'Test phone';
  @override
  Future<Map<String, bool>> checks() async => const {};
  @override
  Future<CaptureAnswer> captureAnswer(Capture capture) async =>
      CaptureAnswer.refused;
  @override
  Future<void> startNursery({required bool camera}) async {}
  @override
  Future<void> stop() async {}
  @override
  Stream<Map<String, dynamic>> get events => const Stream.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
