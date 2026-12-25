import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:night_test/outside/ticket.dart';
import 'package:night_test/pairing/paired_phones.dart';
import 'package:night_test/setup/model.dart';

const pixel = KnownPhone(key: 'pixel', name: 'Pixel 10');
const tablet = KnownPhone(key: 'tablet', name: 'Tablet');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  Future<PairedPhones> restart({bool newInstallation = false}) async {
    final phones = PairedPhones();
    await phones.load(newInstallation: newInstallation);
    return phones;
  }

  Iterable<String> names(PairedPhones phones) =>
      phones.others.map((phone) => phone.name);

  test('a restart changes nothing', () async {
    final before = await restart();
    expect(before.role, isNull);
    await before.add(PhoneRole.nursery, pixel);
    await before.add(PhoneRole.nursery, tablet);
    final after = await restart();
    expect(after.role, PhoneRole.nursery);
    expect(names(after), ['Pixel 10', 'Tablet']);
    expect((await after.key()).public, (await before.key()).public);
  });

  test('listening from outside lasts as long as the pairing', () async {
    final server = OutsideServer.parse('a.example#ABCDEFGHJKLMNPQR')!;
    final nursery = await restart();
    await nursery.add(PhoneRole.nursery, pixel);
    await nursery.setServer(server);
    await nursery.add(PhoneRole.nursery, tablet);
    await nursery.rename('tablet', 'Kitchen');
    await nursery.forget('pixel');
    expect((await restart()).server?.link, server.link);
    await nursery.forget('tablet');
    expect(nursery.server, isNull);

    final ticket = (await FamilyNames.of(await nursery.key()))
        .ticket(server, 'x');
    final parent = await restart();
    await parent.add(PhoneRole.parent, pixel);
    await parent.setTicket(ticket);
    await parent.add(PhoneRole.parent, pixel);
    expect((await restart()).ticket, ticket, reason: 'scanned once more');
    await parent.add(PhoneRole.parent, tablet);
    expect((await restart()).ticket, isNull, reason: 'another nursery');
  });

  test(
    'the network of the nursery phone lasts as long as the pairing',
    () async {
      final nursery = await restart();
      // Made before anybody is paired, and shown in the first code.
      final own = await nursery.ownNetwork();
      await nursery.add(PhoneRole.nursery, pixel);
      await nursery.add(PhoneRole.nursery, tablet);
      await nursery.rename('tablet', 'Kitchen');
      await nursery.setServer(null);
      await nursery.forget('pixel');
      expect(await (await restart()).ownNetwork(), own);
      await nursery.forget('tablet');
      expect((await restart()).network, isNull);

      final parent = await restart();
      await parent.add(PhoneRole.parent, pixel);
      await parent.setNetwork(own);
      await parent.setTicket(null);
      await parent.add(PhoneRole.parent, pixel);
      expect((await restart()).network, own, reason: 'scanned once more');
      await parent.add(PhoneRole.parent, tablet);
      expect((await restart()).network, isNull, reason: 'another nursery');

      await parent.setNetwork(own);
      await parent.add(PhoneRole.nursery, pixel);
      expect(
        await parent.ownNetwork(),
        isNot(own),
        reason: 'that was the other phone’s',
      );
    },
  );

  test('forgetting lasts', () async {
    final phones = await restart();
    await phones.add(PhoneRole.nursery, pixel);
    await phones.add(PhoneRole.nursery, tablet);
    await phones.forget('pixel');
    expect(phones.knows('pixel'), isFalse);
    expect((await restart()).knows('pixel'), isFalse);
    expect((await restart()).knows('tablet'), isTrue);
    await phones.forget('tablet');
    expect((await restart()).role, isNull);
  });

  test('a parent phone that leaves becomes a stranger', () async {
    final phones = await restart();
    await phones.add(PhoneRole.parent, pixel);
    final key = (await phones.key()).public;
    await phones.forget('pixel');
    expect((await phones.key()).public, isNot(key));
  });

  test('a nursery phone can be paired again after its last phone', () async {
    final phones = await restart();
    await phones.add(PhoneRole.nursery, pixel);
    // It is listening with this one, and shows it in the next code.
    final key = (await phones.key()).public;
    await phones.forget('pixel');
    await phones.add(PhoneRole.nursery, tablet);
    expect((await (await restart()).key()).public, key);
  });

  test('changes at the same moment do not undo each other', () async {
    final phones = await restart();
    await phones.add(PhoneRole.nursery, pixel);
    await phones.add(PhoneRole.nursery, tablet);
    await Future.wait([
      phones.forget('pixel'),
      phones.rename('tablet', 'Kitchen'),
      phones.add(PhoneRole.nursery, const KnownPhone(key: 'k', name: 'Rui')),
    ]);
    expect(names(await restart()), ['Kitchen', 'Rui']);
  });

  test('a new name lasts, and changes nothing else', () async {
    final phones = await restart();
    await phones.add(PhoneRole.nursery, pixel);
    await phones.add(PhoneRole.nursery, tablet);
    await phones.rename('pixel', ' Ana\n');
    expect(names(await restart()), ['Ana', 'Tablet']);
    expect((await restart()).knows('pixel'), isTrue);
    await expectLater(phones.rename('stranger', 'X'), throwsStateError);
  });

  test('a phone that fails to be forgotten still counts as known', () async {
    final phones = await restart();
    await phones.add(PhoneRole.nursery, pixel);
    await phones.add(PhoneRole.nursery, tablet);
    FlutterSecureStoragePlatform.instance = _BrokenStorage();
    await expectLater(phones.forget('pixel'), throwsStateError);
    expect(phones.knows('pixel'), isTrue);
  });

  test(
    'a parent phone has one nursery, and changing sides drops all',
    () async {
      final phones = await restart();
      await phones.add(PhoneRole.parent, pixel);
      await phones.add(PhoneRole.parent, tablet);
      expect(names(phones), ['Tablet']);
      await phones.add(PhoneRole.nursery, pixel);
      expect(names(phones), ['Pixel 10']);
    },
  );

  test('a new installation starts with nobody', () async {
    await (await restart()).add(PhoneRole.nursery, pixel);
    expect((await restart(newInstallation: true)).role, isNull);
    expect((await restart()).role, isNull);
  });

  test('a damaged record does not put the key in the log', () async {
    FlutterSecureStorage.setMockInitialValues({
      'paired_phones': '{"own":"SECRET',
    });
    await expectLater(
      restart(),
      throwsA(predicate((error) => !'$error'.contains('SECRET'))),
    );
  });

  test('a name from another phone is kept short and plain', () {
    String name(Object? name) =>
        KnownPhone.introduced(key: 'k', name: name).name;
    expect(name('  Carla’s\n\u200b phone '), 'Carla’s phone');
    expect(name('x' * 500), hasLength(30));
    expect(name(null), '?');
    expect(name(3), '?');
  });
}

class _BrokenStorage extends FlutterSecureStoragePlatform {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw StateError('broken');
}
