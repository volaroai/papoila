import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:night_test/host.dart';
import 'package:night_test/pairing/finder.dart';
import 'package:night_test/pairing/paired_phones.dart';
import 'package:night_test/pairing/secure_link.dart';
import 'package:night_test/setup/model.dart';

/// What pairing needs from the phone itself: protected storage and multicast
/// DNS. Needs a phone or an emulator, and erases that app's pairings:
/// flutter test integration_test/phone_test.dart
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('protected storage keeps a pairing', (tester) async {
    await tester.runAsync(() async {
      final before = PairedPhones();
      await before.load(newInstallation: true);
      await before.add(
        PhoneRole.nursery,
        const KnownPhone(key: 'pixel', name: 'Pixel 10'),
      );
      final after = PairedPhones();
      await after.load(newInstallation: false);
      expect(after.knows('pixel'), isTrue);
      expect((await after.key()).public, (await before.key()).public);
      await after.forget('pixel');
      final last = PairedPhones();
      await last.load(newInstallation: false);
      expect(last.role, isNull);
    });
  });

  testWidgets('a nursery phone is found by its key alone', (tester) async {
    await tester.runAsync(() async {
      final host = NativeHost();
      expect(await host.phoneName(), isNotEmpty);
      final key = phoneKeyText((await PairedPhones().key()).public);
      final announcer = NurseryAnnouncer(host: host, nurseryKey: key)..start();
      final places = await NurseryFinder(
        host: host,
        nurseryKey: key,
      ).places().toList();
      await announcer.stop();
      final own = await localAddresses();
      // ignore: avoid_print
      print('own $own, found $places');
      // Nothing answers on the port, so only multicast DNS can know this.
      expect(own, containsAll(places));
      expect(places, isNotEmpty);
    });
  });
}
