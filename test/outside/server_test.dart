import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:night_test/light.dart';
import 'package:night_test/link.dart';
import 'package:night_test/night/settings.dart';
import 'package:night_test/outside/door.dart';
import 'package:night_test/outside/server_line.dart';
import 'package:night_test/outside/ticket.dart';
import 'package:night_test/pairing/family.dart';
import 'package:night_test/pairing/noise.dart';
import 'package:night_test/pairing/paired_phones.dart';
import 'package:night_test/pairing/secure_link.dart';
import 'package:night_test/setup/model.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../support/fakes.dart';
import '../support/server.dart';

Future<void> until(FutureOr<bool> Function() holds, String reason) async {
  final deadline = DateTime.now().add(const Duration(seconds: 12));
  while (!await holds()) {
    if (DateTime.now().isAfter(deadline)) fail('Never: $reason');
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

/// The app's own code against the real server, with only the media left out.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // The test binding answers every request with a 400 of its own.
  HttpOverrides.global = null;
  late LocalServer server;
  late PairedPhones phones;
  late NurseryLink link;
  late FamilyNames names;
  late OutsideDoor door;
  late NurseryFamily desk;
  late NoiseKey ana, rui;

  String id(NoiseKey key) => phoneKeyText(key.public);
  OutsideTicket ticketOf(NoiseKey key) => names.ticket(phones.server!, id(key));

  Future<void> openWith(Map<String, String> settings) async {
    server = await LocalServer.start(settings: settings);
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.withData({});
    phones = PairedPhones();
    ana = await NoiseKey.generate();
    rui = await NoiseKey.generate();
    await phones.add(PhoneRole.nursery, KnownPhone(key: id(ana), name: 'Ana'));
    names = await FamilyNames.of(await phones.key());
    link = NurseryLink(
      host: FakeHost(),
      key: await phones.key(),
      knows: phones.knows,
      camera: CameraChoice.off,
      onManage: (line) => desk.serve(line),
    );
    door = OutsideDoor(
      host: FakeHost(),
      phones: phones,
      names: names,
      link: link,
    )..start();
    desk = NurseryFamily(
      host: FakeHost(),
      phones: phones,
      settings: Settings(),
      link: () => link,
      door: () => door,
    );
    expect(door.state, OutsideState.off);
    expect(await desk.setOutside(server.link), isTrue);
    await until(() => door.state == OutsideState.ready, 'ready');
  }

  tearDown(() async {
    door.stop();
    await link.stop();
    await server.remove();
  });

  /// What the nursery phone answers to a phone with [key].
  Future<Map<String, dynamic>> ask(
    NoiseKey key, {
    OutsideTicket? ticket,
    void Function(ServerLine)? onLine,
  }) async {
    final line = await ServerLine.dial(ticket ?? ticketOf(key));
    onLine?.call(line);
    final secure = await SecureLink.callOver(
      line,
      key: key,
      nurseryKey: id(await phones.key()),
    );
    await secure.send({'type': 'manage'});
    final answer = await secure.messages.first;
    await secure.close();
    return answer;
  }

  Matcher refusedWith(int status) => throwsA(
    isA<WebSocketException>().having(
      (it) => it.httpStatusCode,
      'status',
      status,
    ),
  );

  group('the server', () {
    test('connects a paired phone, and no other', () async {
      await openWith(const {});
      expect((await ask(ana))['type'], 'family');
      await expectLater(ask(rui), refusedWith(403));
      // Even if the server lets a stranger through, or a ticket is stolen.
      final answer = await ask(rui, ticket: ticketOf(ana));
      expect(answer, {'type': 'refused', 'reason': 'not_paired'});
    });

    test('lets in a phone from the moment it is paired, and cuts it off the '
        'moment it is removed', () async {
      await openWith(const {});
      await phones.add(
        PhoneRole.nursery,
        KnownPhone(key: id(rui), name: 'Rui'),
      );
      await until(() async {
        try {
          return (await ask(rui))['type'] == 'family';
        } on WebSocketException {
          return false;
        }
      }, 'Rui gets in');
      final line = await ServerLine.dial(ticketOf(rui));
      final ended = line.incoming.drain<void>();
      await desk.removePhone(id(rui));
      await ended.timeout(const Duration(seconds: 3));
      await expectLater(ask(rui), refusedWith(403));
      expect((await ask(ana))['type'], 'family');
    });

    test('pairs nobody, even with the code on the screen', () async {
      await openWith(const {});
      const code = 'ABCDEFGHJKLMNPQR';
      link.invite(code, name: 'Huawei', life: const Duration(minutes: 10));
      final line = await ServerLine.dial(ticketOf(ana));
      await expectLater(
        SecureLink.callOver(
          line,
          key: rui,
          nurseryKey: id(await phones.key()),
          code: code,
        ),
        throwsA(isA<SocketException>()),
      );
      expect(link.newcomer, isNull);
    });

    test('takes no nursery phone without the setup code', () async {
      await openWith(const {});
      await desk.setOutside(
        'http://127.0.0.1:${server.port}/#WRONGWRONGWRONG9',
      );
      await until(() => door.state == OutsideState.wrongCode, 'refused');
      expect(await desk.setOutside('hello'), isFalse);
      await desk.setOutside(server.link);
      await until(() => door.state == OutsideState.ready, 'ready again');
    });

    test('ends every line when it is turned off', () async {
      await openWith(const {});
      final ticket = ticketOf(ana);
      await desk.setOutside(null);
      expect(door.state, OutsideState.off);
      await until(() async {
        try {
          await ask(ana, ticket: ticket);
          return false;
        } on WebSocketException catch (error) {
          return error.httpStatusCode == 503;
        }
      }, 'the nursery phone has left the server');
    });

    test('is found again after a crash, with nothing to set up', () async {
      await openWith(const {});
      await server.kill();
      await until(() => door.state != OutsideState.ready, 'noticed');
      server = await server.restart();
      await until(() => door.state == OutsideState.ready, 'back');
      expect((await ask(ana))['type'], 'family');
    });

    test('gives both ends the relay, until the month is used up', () async {
      await openWith(const {
        'TURN_URLS': 'turn:turn.example:3478?transport=udp',
        'TURN_SECRET': 'proof',
        'RELAY_GB_A_MONTH': '1',
      });
      late ServerLine first, second, third;
      await ask(ana, onLine: (line) => first = line);
      final access = first.iceServers.single;
      expect(access['urls'], ['turn:turn.example:3478?transport=udp']);
      expect(access['credential'], isNotEmpty);
      await ask(ana, onLine: (line) => second = line);
      expect(second.iceServers, first.iceServers, reason: 'kept for hours');
      final reporting = await ServerLine.dial(ticketOf(ana));
      reporting.reportRelayed(1000 * 1000 * 1000);
      reporting.close();
      await until(() async {
        await ask(ana, onLine: (line) => third = line);
        return !jsonEncode(third.iceServers).contains('turn:');
      }, 'the relay stops');
      expect(jsonEncode(third.iceServers), contains('stun:'));
    });

    test('is where a parent phone asks who may listen when away', () async {
      await openWith(const {});
      final away = PairedPhones();
      final own = id(await away.key());
      await away.add(
        PhoneRole.parent,
        KnownPhone(key: id(await phones.key()), name: 'Huawei'),
      );
      await phones.add(PhoneRole.nursery, KnownPhone(key: own, name: 'Away'));
      await away.setTicket(names.ticket(phones.server!, own));
      final family = ParentFamily(
        host: FakeHost(),
        phones: away,
        settings: Settings(),
        onLeft: () async {},
        port: 1, // nobody at home
      );
      FamilyNews? news;
      final watching = family.watchPhones().listen((it) => news = it);
      await until(() => news?.outside == OutsideState.ready, 'an answer');
      expect(await family.setOutside('nonsense'), isFalse);
      await watching.cancel();
    });
  }, skip: noServer);
}
