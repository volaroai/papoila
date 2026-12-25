import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:night_test/light.dart';
import 'package:night_test/link.dart';
import 'package:night_test/night/settings.dart';
import 'package:night_test/pairing/family.dart';
import 'package:night_test/pairing/paired_phones.dart';
import 'package:night_test/pairing/pairing_code.dart';
import 'package:night_test/pairing/secure_link.dart';
import 'package:night_test/setup/model.dart';
import 'package:night_test/trouble.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../support/fakes.dart';

/// A parent phone with its list of phones open.
class Parent {
  Parent(this.phones, this.family) {
    _watching = family.watchPhones().listen((news) => this.news = news);
  }

  final PairedPhones phones;
  final ParentFamily family;
  late final StreamSubscription<FamilyNews> _watching;
  FamilyNews? news;
  bool left = false;

  Future<void> close() => _watching.cancel();

  /// Names of the parent phones it shows.
  List<String> get names => [
    for (final phone in news?.phones ?? const <FamilyPhone>[])
      if (phone.role == PhoneRole.parent) phone.name,
  ];
}

Future<void> until(bool Function() holds, {String? reason}) async {
  final deadline = DateTime.now().add(const Duration(seconds: 6));
  while (!holds()) {
    if (DateTime.now().isAfter(deadline)) fail(reason ?? 'It never happened');
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

/// Real sockets and real cryptography between one nursery phone and several
/// parent phones, with only the media left out.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late PairedPhones nursery;
  late NurseryLink link;
  late NurseryFamily desk;
  late String nurseryKey;
  late int port;
  final parents = <Parent>[];

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.withData({
          'nurseryAddress': '127.0.0.1',
        });
    nursery = PairedPhones();
    desk = NurseryFamily(
      host: FakeHost(),
      phones: nursery,
      settings: Settings(),
      link: () => link,
    );
    link = NurseryLink(
      host: FakeHost(),
      key: await nursery.key(),
      knows: nursery.knows,
      camera: CameraChoice.off,
      onManage: desk.serve,
      port: 0,
    );
    nurseryKey = phoneKeyText(link.key.public);
    port = await link.answerCalls();
  });
  tearDown(() async {
    for (final parent in parents) {
      await parent.close();
    }
    parents.clear();
    await link.stop();
  });

  Future<String> keyOf(PairedPhones phones) async =>
      phoneKeyText((await phones.key()).public);

  Future<PairedPhones> newPhone() async {
    final phones = PairedPhones();
    await phones.add(
      PhoneRole.parent,
      KnownPhone(key: nurseryKey, name: 'Huawei'),
    );
    return phones;
  }

  Parent open(PairedPhones phones) {
    late final Parent parent;
    parent = Parent(
      phones,
      ParentFamily(
        host: FakeHost(),
        phones: phones,
        settings: Settings(),
        onLeft: () async => parent.left = true,
        port: port,
      ),
    );
    parents.add(parent);
    return parent;
  }

  Future<Parent> paired(String name) async {
    final phones = await newPhone();
    await nursery.add(
      PhoneRole.nursery,
      KnownPhone(key: await keyOf(phones), name: name),
    );
    final parent = open(phones);
    await until(() => parent.names.contains(name));
    return parent;
  }

  Future<SecureLink> call(PairedPhones phones, {String? code}) async =>
      SecureLink.call(
        '127.0.0.1',
        key: await phones.key(),
        nurseryKey: nurseryKey,
        code: code,
        port: port,
      );

  /// What a phone does with a code that it scanned. False when refused.
  Future<bool> scan(PairedPhones phones, String payload) async {
    final code = PairingInvitation.parse(payload)!;
    expect(code.nurseryKey, nurseryKey);
    try {
      final line = await call(phones, code: code.code);
      await line.send({'type': 'pair', 'name': 'Pixel 10'});
      final answers = await line.messages.toList();
      await line.close();
      return answers.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// Why the nursery phone does not talk to it about the list. Null if it does.
  Future<Object?> refusal(PairedPhones phones) async {
    final line = await call(phones);
    await line.send({'type': 'manage'});
    final answer = await line.messages.first;
    await line.close();
    return answer['reason'];
  }

  test('a paired phone lets in another, and both see both', () async {
    final ana = await paired('Ana');
    final code = await ana.family.createPairingCode();
    final scanned = ana.family.watchPairing(code).first;
    final phones = await newPhone();
    expect(await scan(phones, code.payload), isTrue);
    expect((await scanned).name, 'Pixel 10');
    expect(nursery.knows(await keyOf(phones)), isFalse, reason: 'not yet');
    expect(await refusal(phones), 'not_paired');

    await ana.family.acceptPhone();
    expect(nursery.knows(await keyOf(phones)), isTrue);
    await until(() => ana.names.length == 2);
    final rui = open(phones);
    await until(() => rui.names.length == 2);
    expect(rui.names, ['Pixel 10', 'Ana'], reason: 'its own name first');
    expect(rui.news!.answer, NurseryAnswer.given);
    expect(await scan(await newPhone(), code.payload), isFalse);
  });

  test('going back lets nobody in', () async {
    final ana = await paired('Ana');
    final code = await ana.family.createPairingCode();
    final scanned = ana.family.watchPairing(code).first;
    final phones = await newPhone();
    await scan(phones, code.payload);
    await scanned;
    await ana.family.cancelPairing();
    expect(link.newcomer, isNull);
    expect(nursery.others, hasLength(1));
    expect(await scan(phones, code.payload), isFalse);
  });

  test('a code ends with the call of the phone that showed it', () async {
    final ana = await paired('Ana');
    final code = await ana.family.createPairingCode();
    await scan(await newPhone(), code.payload);
    expect(link.newcomer, isNotNull);
    await ana.close();
    await until(() => link.newcomer == null);
    expect(await scan(await newPhone(), code.payload), isFalse);
  });

  test('a second code replaces the first, and its phone is told', () async {
    final ana = await paired('Ana'), rui = await paired('Rui');
    final first = await ana.family.createPairingCode();
    final told = expectLater(
      ana.family.watchPairing(first),
      emitsError(isA<TroubleException>()),
    );
    final second = await rui.family.createPairingCode();
    await told;
    expect(await scan(await newPhone(), first.payload), isFalse);
    expect(await scan(await newPhone(), second.payload), isTrue);
  });

  test('a new name reaches every phone', () async {
    final ana = await paired('Pixel 10'), rui = await paired('Rui');
    await rui.family.renamePhone(await keyOf(ana.phones), 'Ana');
    await until(() => ana.names.first == 'Ana' && rui.names.last == 'Ana');
  });

  test('a removed phone is cut off at once, and the others are not', () async {
    final ana = await paired('Ana'), rui = await paired('Rui');
    await ana.family.removePhone(await keyOf(rui.phones));
    expect(nursery.knows(await keyOf(rui.phones)), isFalse);
    expect(await refusal(rui.phones), 'not_paired');
    await until(() => rui.news!.answer == NurseryAnswer.notPaired);
    expect(rui.names, ['Test phone'], reason: 'it is told nothing more');
    await until(() => ana.names.length == 1);
    expect(ana.news!.answer, NurseryAnswer.given);
    await expectLater(
      rui.family.renamePhone(await keyOf(ana.phones), 'Gone'),
      throwsA(anything),
    );
    expect(nursery.others.single.name, 'Ana');
  }, timeout: const Timeout(Duration(seconds: 40)));

  test('a phone that leaves takes itself off the list', () async {
    final ana = await paired('Ana'), rui = await paired('Rui');
    await rui.family.removePhone(nurseryKey);
    expect(rui.left, isTrue);
    expect(rui.phones.role, isNull);
    await until(() => ana.names.length == 1);
    expect(nursery.others.single.name, 'Ana');
  });

  test('a stranger learns nothing', () async {
    await paired('Ana');
    final line = await call(await newPhone());
    await line.send({'type': 'manage'});
    await line.send({'type': 'invite', 'n': 1});
    expect(await line.messages.toList(), [
      {'type': 'refused', 'reason': 'not_paired'},
    ]);
  });

  test('says so when the nursery phone goes away, and recovers', () async {
    final ana = await paired('Ana');
    await link.stop();
    await until(() => ana.news!.answer == NurseryAnswer.none);
    expect(ana.news!.phones.map((phone) => phone.name), [
      'Test phone',
      'Huawei',
    ]);
    link = NurseryLink(
      host: FakeHost(),
      key: await nursery.key(),
      knows: nursery.knows,
      camera: CameraChoice.off,
      onManage: desk.serve,
      port: port,
    );
    await link.answerCalls();
    await until(() => ana.news!.answer == NurseryAnswer.given);
  });
}
