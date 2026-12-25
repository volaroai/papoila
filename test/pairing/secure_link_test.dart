import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:night_test/light.dart';
import 'package:night_test/link.dart';
import 'package:night_test/pairing/noise.dart';
import 'package:night_test/pairing/own_network.dart';
import 'package:night_test/pairing/secure_link.dart';

import '../support/fakes.dart';

const code = 'ABCDEFGHJKLMNPQR';
const life = Duration(minutes: 10);

/// Real sockets and real cryptography, with only the media left out.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late NoiseKey nurseryKey, parentKey, strangerKey;
  late String nurseryName;
  late Set<String> known;
  late NurseryLink nursery;
  late int port;

  setUp(() async {
    nurseryKey = await NoiseKey.generate();
    parentKey = await NoiseKey.generate();
    strangerKey = await NoiseKey.generate();
    nurseryName = phoneKeyText(nurseryKey.public);
    known = {};
    nursery = NurseryLink(
      host: FakeHost(),
      key: nurseryKey,
      knows: (key) => known.contains(key),
      camera: CameraChoice.off,
      port: 0,
    );
    port = await nursery.answerCalls();
  });
  tearDown(() => nursery.stop());

  Future<SecureLink> call(
    NoiseKey key, {
    String? code,
    String? expect,
    int? through,
  }) => SecureLink.call(
    '127.0.0.1',
    key: key,
    nurseryKey: expect ?? nurseryName,
    code: code,
    port: through ?? port,
  );

  /// What the nursery phone says to a phone that asks to be paired.
  Future<Map<String, dynamic>?> pair(NoiseKey key, String code) async {
    final SecureLink link;
    try {
      link = await call(key, code: code);
    } on NoiseException {
      return null;
    } on SocketException {
      return null;
    }
    await link.send({'type': 'pair', 'name': 'Pixel\n\u202e10'});
    final answers = await link.messages.toList();
    await link.close();
    return answers.singleOrNull;
  }

  Future<Map<String, dynamic>> join(NoiseKey key) async {
    final link = await call(key);
    await link.send({'type': 'join'});
    final answer = await link.messages.first;
    await link.close();
    return answer;
  }

  test('the code lets in one phone, by its key', () async {
    nursery.invite(code, name: 'Huawei', life: life);
    expect(await pair(parentKey, code), {'type': 'paired', 'name': 'Huawei'});
    expect(nursery.newcomer!.key, phoneKeyText(parentKey.public));
    expect(nursery.newcomer!.name, 'Pixel 10', reason: 'no control characters');
    expect(await pair(strangerKey, code), isNull);
    expect(nursery.newcomer!.key, phoneKeyText(parentKey.public));
    // The answer may have been lost on the way.
    expect(await pair(parentKey, code), isNotNull);
  });

  test('a wrong, withdrawn or missing code lets nobody in', () async {
    expect(await pair(parentKey, code), isNull, reason: 'nothing on screen');
    nursery.invite(code, name: 'Huawei', life: life);
    expect(await pair(parentKey, 'ABCDEFGHJKLMNPQ2'), isNull);
    nursery.invite('ABCDEFGHJKLMNPQ3', name: 'Huawei', life: life);
    expect(await pair(parentKey, code), isNull);
    nursery.invite(code, name: 'Huawei', life: Duration.zero);
    expect(await pair(parentKey, code), isNull, reason: 'too late');
    await nursery.withdraw(nursery.invite(code, name: 'Huawei', life: life));
    expect(await pair(parentKey, code), isNull);
    expect(nursery.newcomer, isNull);
  });

  test('a phone without the code cannot listen', () async {
    nursery.invite(code, name: 'Huawei', life: life);
    expect(await join(strangerKey), {
      'type': 'refused',
      'reason': 'not_paired',
    });
  });

  test('a forgotten phone is told so, and stays out', () async {
    known = {phoneKeyText(strangerKey.public)};
    expect((await join(parentKey))['reason'], 'not_paired');
    await nursery.cutOff(phoneKeyText(parentKey.public));
    expect((await join(parentKey))['reason'], 'not_paired');
  });

  test('only a paired phone learns the nursery phone’s own network', () async {
    final own = OwnNetwork.random();
    final telling = NurseryLink(
      host: FakeHost(),
      key: nurseryKey,
      knows: (key) => known.contains(key),
      camera: CameraChoice.off,
      port: 0,
      network: () async => own,
    );
    addTearDown(telling.stop);
    final port = await telling.answerCalls();
    Future<List<Map<String, dynamic>>> told(NoiseKey key) async {
      final link = await call(key, through: port);
      await link.send({'type': 'join'});
      final first = await link.messages.take(1).toList();
      await link.close();
      return first;
    }

    expect((await told(strangerKey)).single['type'], isNot('network'));
    known.add(phoneKeyText(parentKey.public));
    expect((await told(parentKey)).single, {
      'type': 'network',
      'network': own.text,
    });
  });

  test('another phone at the old address is not the nursery', () async {
    await expectLater(
      call(parentKey, expect: phoneKeyText(strangerKey.public)),
      throwsA(isA<NoiseException>()),
    );
  });

  test('a typed code is no use to somebody who poses as the nursery', () async {
    final impostor = await ServerSocket.bind('127.0.0.1', 0);
    addTearDown(impostor.close);
    impostor.listen((socket) {
      // It has a key, but can only guess the code.
      SecureLink.answer(
        socket,
        key: strangerKey,
        code: 'ABCDEFGHJKLMNPQ2',
      ).then((_) {}, onError: (_) {});
    });
    final link = await SecureLink.call(
      '127.0.0.1',
      key: parentKey,
      code: code,
      port: impostor.port,
    );
    expect(await link.messages.toList(), isEmpty);
  });

  /// Passes bytes between both phones and lets [change] spoil them.
  Future<int> relay(
    Uint8List Function(Uint8List data, {required bool fromParent, int part})
    change,
  ) async {
    final middle = await ServerSocket.bind('127.0.0.1', 0);
    addTearDown(middle.close);
    middle.listen((parent) async {
      final other = await Socket.connect('127.0.0.1', port);
      void pass(Socket from, Socket to, {required bool fromParent}) {
        var part = 0;
        from.listen(
          (data) => to.add(change(data, fromParent: fromParent, part: part++)),
          onDone: to.destroy,
          onError: (_) => to.destroy(),
        );
        to.done.then((_) {}, onError: (_) {});
      }

      pass(parent, other, fromParent: true);
      pass(other, parent, fromParent: false);
    });
    return middle.port;
  }

  test('nothing readable crosses the network', () async {
    known = {};
    final seen = BytesBuilder();
    final through = await relay((data, {required fromParent, part = 0}) {
      seen.add(data);
      return data;
    });
    final link = await call(parentKey, through: through);
    await link.send({'type': 'join'});
    await link.messages.first;
    await link.close();
    final text = String.fromCharCodes(seen.toBytes());
    expect(text, isNot(contains('join')));
    expect(text, isNot(contains('refused')));
    expect(text, isNot(contains(String.fromCharCodes(parentKey.public))));
  });

  for (final (name, spoilsParent, spoilsPart) in const [
    ('the greeting', true, 0),
    ('the nursery’s key', false, 0),
    ('the parent’s key', true, 1),
  ]) {
    test('a change to $name on the way ends the call', () async {
      known = {phoneKeyText(parentKey.public)};
      final spoiled = await relay(
        (data, {required fromParent, part = 0}) =>
            fromParent == spoilsParent && part == spoilsPart
            ? (Uint8List.fromList(data)..last ^= 1)
            : data,
      );
      Object? heard;
      try {
        final link = await call(parentKey, through: spoiled);
        await link.send({'type': 'join'});
        heard = await link.messages.toList();
      } on NoiseException {
        heard = [];
      } on SocketException {
        heard = [];
      }
      expect(heard, isEmpty);
    });
  }

  test('someone who sends too much, or nothing, is cut off', () async {
    final loud = await Socket.connect('127.0.0.1', port);
    loud.add([0xff, 0xff, 1]);
    expect(await loud.toList().timeout(const Duration(seconds: 2)), isEmpty);
    final silent = await Socket.connect('127.0.0.1', port);
    expect(await silent.toList().timeout(const Duration(seconds: 7)), isEmpty);
  });

  test('a message sent while hanging up goes nowhere', () async {
    final server = await ServerSocket.bind('127.0.0.1', 0);
    final answered = server.first.then(
      (socket) => SecureLink.answer(socket, key: nurseryKey),
    );
    final link = await call(parentKey, through: server.port);
    final other = await answered;
    // More than the network holds, to a phone that reads none of it.
    for (var i = 0; i < 300; i++) {
      await link.send({'filler': 'x' * 60000});
    }
    final closed = link.close();
    await Future<void>.delayed(const Duration(milliseconds: 100));
    await link.send({'type': 'candidate'});
    await closed;
    await other.close();
  });

  test('a phone with some key cannot just stay on the line', () async {
    final link = await call(strangerKey);
    expect(
      await link.messages.toList().timeout(const Duration(seconds: 12)),
      isEmpty,
    );
  });

  test('silent callers cannot use up the phone', () async {
    final callers = [
      for (var i = 0; i < 40; i++) await Socket.connect('127.0.0.1', port),
    ];
    await Future<void>.delayed(const Duration(seconds: 6));
    expect((await join(parentKey))['reason'], 'not_paired');
    for (final caller in callers) {
      caller.destroy();
    }
  });
}
