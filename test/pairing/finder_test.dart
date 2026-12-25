import 'dart:async';
import 'dart:io';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:night_test/pairing/finder.dart';
import 'package:night_test/pairing/own_network.dart';
import 'package:night_test/pairing/pairing_code.dart';

import '../support/fakes.dart';

void main() {
  test('phones of one home are told from those of two', () {
    expect(onSameNetwork('192.168.1.7', '192.168.1.200'), isTrue);
    expect(onSameNetwork('192.168.1.7', '192.168.10.7'), isFalse);
    expect(onSameNetwork('192.168.1.7', '10.0.0.7'), isFalse);
  });

  TestWidgetsFlutterBinding.ensureInitialized();
  final key = 'k' * 43;

  test('keeps trying the last address, then gives up', () {
    fakeAsync((time) {
      final tried = <String>[];
      var done = false;
      final finder = NurseryFinder(
        host: FakeHost(),
        nurseryKey: key,
        last: '192.168.1.2',
      );
      finder.places().listen(tried.add, onDone: () => done = true);
      time.elapse(const Duration(seconds: 1));
      expect(tried, ['192.168.1.2']);
      time.elapse(const Duration(seconds: 5));
      expect(tried, hasLength(3));
      time.elapse(const Duration(seconds: 10));
      expect(done, isTrue);
    });
  });

  test('tries the server only when the home network is silent', () async {
    final places = <String>[];
    Future<void> look({required bool ticket}) async {
      places.clear();
      final looking = NurseryFinder(
        host: FakeHost(),
        nurseryKey: key,
        last: '192.168.1.2',
        canCallOutside: () => ticket,
      ).places().listen(places.add);
      await Future<void>.delayed(const Duration(milliseconds: 5500));
      await looking.cancel();
    }

    await look(ticket: true);
    expect(places.first, '192.168.1.2');
    expect(places, contains(outsidePlace));
    await look(ticket: false);
    expect(places, isNot(contains(outsidePlace)));
  });

  test('looks only in home networks', () async {
    expect(isHomeAddress('192.168.8.100'), isTrue);
    expect(isHomeAddress('10.0.0.3'), isTrue);
    expect(isHomeAddress('172.20.10.2'), isTrue);
    expect(isHomeAddress('172.32.0.1'), isFalse);
    expect(isHomeAddress('100.64.3.4'), isFalse, reason: 'mobile network');
    expect(await scanNetworks(['100.64.3.4', '8.8.8.8']).toList(), isEmpty);
  });

  test('finds a phone that moved, by asking the whole network', () async {
    final own = (await localAddresses()).where(isHomeAddress).firstOrNull;
    if (own == null) return markTestSkipped('No home network here');
    final server = await ServerSocket.bind(own, 0);
    addTearDown(server.close);
    server.listen((socket) => socket.destroy());
    final network = own.substring(0, own.lastIndexOf('.'));
    final found = await scanNetworks(
      ['$network.0'],
      port: server.port,
      patience: const Duration(milliseconds: 300),
    ).toList();
    expect(found, contains(own));
  });

  test('without any answer there is an error, not a wait', () async {
    await expectLater(
      callNursery(const Stream.empty(), (_) => throw UnimplementedError()),
      throwsA(isA<SocketException>()),
    );
    await expectLater(
      callNursery(
        Stream.fromIterable(['a', 'b']),
        (address) async => throw TimeoutException(address),
      ),
      throwsA(isA<TimeoutException>()),
    );
  });

  test('a code survives the QR code, and nothing else is one', () {
    final invitation = PairingInvitation(
      code: newPairingCode(),
      addresses: const ['192.168.1.20', '10.0.0.3'],
      nurseryKey: key,
    );
    final read = PairingInvitation.parse(invitation.payload)!;
    expect(read.code, invitation.code);
    expect(read.addresses, invitation.addresses);
    expect(read.nurseryKey, key);
    expect(normalizeCode(invitation.spacedCode.toLowerCase()), read.code);
    for (final other in [
      'https://example.com',
      'nightmonitor:1:${invitation.code}:192.168.1.20',
      'nightmonitor:2:${invitation.code}:short:192.168.1.20',
      'nightmonitor:2:${invitation.code}:$key:example.com',
      'nightmonitor:2:SHORT:$key:192.168.1.20',
    ]) {
      expect(PairingInvitation.parse(other), isNull, reason: other);
    }
    // Phones on their own network say so, for the new phone to join it.
    final network = OwnNetwork.random();
    final without = PairingInvitation(
      code: invitation.code,
      addresses: const ['192.168.49.1'],
      nurseryKey: key,
      network: network,
    );
    expect(PairingInvitation.parse(without.payload)!.network, network);
    expect(read.network, isNull);
    expect(PairingInvitation.parse('${invitation.payload}:HomeWifi,x'), isNull);
    expect({for (var i = 0; i < 100; i++) newPairingCode()}, hasLength(100));
  });
}
