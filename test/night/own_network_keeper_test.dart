import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:night_test/host.dart';
import 'package:night_test/night/own_network_keeper.dart';
import 'package:night_test/night/settings.dart';
import 'package:night_test/pairing/own_network.dart';
import 'package:night_test/pairing/paired_phones.dart';
import 'package:night_test/setup/model.dart';
import 'package:night_test/trouble.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../support/fakes.dart';

const nursery = KnownPhone(key: 'nursery', name: 'Nursery');
const parent = KnownPhone(key: 'parent', name: 'Parent');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeHost host;
  late PairedPhones phones;
  late Settings settings;
  late OwnNetworkKeeper keeper;

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    host = FakeHost();
    phones = PairedPhones();
    await phones.load(newInstallation: false);
    settings = Settings();
    keeper = OwnNetworkKeeper(host: host, phones: phones, settings: settings);
  });

  Matcher fails(Trouble trouble) => throwsA(
    isA<TroubleException>().having((it) => it.trouble, 'trouble', trouble),
  );

  test('the nursery phone makes the same network every night', () async {
    await keeper.make();
    final first = keeper.current;
    await phones.add(PhoneRole.nursery, parent);
    await keeper.leave();
    expect(keeper.inUse, isFalse);

    final restarted = PairedPhones();
    await restarted.load(newInstallation: false);
    final later = OwnNetworkKeeper(
      host: host,
      phones: restarted,
      settings: settings,
    );
    expect(await settings.withoutWifi(), isTrue);
    await later.make(mayAsk: false);
    expect(later.current, first);
    expect(host.calls, [
      'makeNetwork ${first!.name}',
      'leaveNetwork',
      'makeNetwork ${first.name} silently',
    ]);
  });

  test('a parent phone goes back without a scan', () async {
    expect(keeper.canJoin, isFalse);
    final network = OwnNetwork.random();
    await phones.add(PhoneRole.parent, nursery, network: network);
    expect(keeper.canJoin, isTrue);
    expect(keeper.name, network.name);
    var told = 0;
    keeper.onJoined = () => told++;
    await keeper.join();
    expect(told, 1);
    expect(keeper.nursery, '192.168.49.1');
    expect(keeper.isOwn('192.168.49.1'), isTrue);
    expect(keeper.isOwn('192.168.1.20'), isFalse);
    expect(await settings.withoutWifi(), isTrue);
  });

  test('says what went wrong, and is not on a network then', () async {
    await phones.add(PhoneRole.parent, nursery, network: OwnNetwork.random());
    for (final (answer, making, joining) in [
      (NetworkAnswer.wifiOff, Trouble.wifiOff, Trouble.wifiOff),
      (
        NetworkAnswer.notAllowed,
        Trouble.networkNotAllowed,
        Trouble.networkNotAllowed,
      ),
      (NetworkAnswer.failed, Trouble.networkFailed, Trouble.notJoined),
    ]) {
      host.networkAnswer = answer;
      await expectLater(keeper.make(), fails(making));
      await expectLater(keeper.join(), fails(joining));
      expect(keeper.inUse, isFalse);
      expect(await settings.withoutWifi(), isFalse);
    }
  });

  test('back on an ordinary Wi-Fi, the next night starts there', () async {
    await keeper.make();
    await keeper.reached(overOwn: true);
    expect(await settings.withoutWifi(), isTrue);
    await keeper.reached(overOwn: false);
    expect(await settings.withoutWifi(), isFalse);
  });
}
