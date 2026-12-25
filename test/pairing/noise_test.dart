import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:night_test/pairing/noise.dart';

Uint8List bytes(String hex) => Uint8List.fromList([
  for (var i = 0; i < hex.length; i += 2)
    int.parse(hex.substring(i, i + 2), radix: 16),
]);

void main() {
  // From the "cacophony" set, as copied by the Rust implementation "snow":
  // https://github.com/mcginty/snow/blob/main/tests/vectors/cacophony.txt
  final vectors = jsonDecode(
    File('test/pairing/noise_vectors.json').readAsStringSync(),
  ) as List;

  for (final vector in vectors.cast<Map<String, dynamic>>()) {
    final name = vector['protocol_name'] as String;
    test('$name gives the published bytes', () async {
      Future<NoiseHandshake> side(String prefix) async => NoiseHandshake(
        pattern: NoisePattern.values.singleWhere((it) => it.protocol == name),
        initiator: prefix == 'init',
        key: await NoiseKey.fromPrivate(
          bytes(vector['${prefix}_static'] as String),
        ),
        prologue: bytes(vector['${prefix}_prologue'] as String),
        secret: switch (vector['${prefix}_psks']) {
          [final String psk] => bytes(psk),
          _ => null,
        },
        ephemeralForTest: await NoiseKey.fromPrivate(
          bytes(vector['${prefix}_ephemeral'] as String),
        ),
      );
      final initiator = await side('init');
      final responder = await side('resp');
      final messages = (vector['messages'] as List).cast<Map>();
      for (final (i, message) in messages.take(3).indexed) {
        final (from, to) = i.isEven
            ? (initiator, responder)
            : (responder, initiator);
        final payload = bytes(message['payload'] as String);
        final sent = await from.write(payload);
        expect(sent, bytes(message['ciphertext'] as String));
        expect(await to.read(sent), payload);
      }
      expect(initiator.hash, bytes(vector['handshake_hash'] as String));
      expect(responder.hash, initiator.hash);
      final a = initiator.split(), b = responder.split();
      for (final (i, message) in messages.skip(3).indexed) {
        final (send, receive) = i.isEven
            ? (b.send, a.receive)
            : (a.send, b.receive);
        final payload = bytes(message['payload'] as String);
        final sent = await send.encrypt(payload);
        expect(sent, bytes(message['ciphertext'] as String));
        expect(await receive.decrypt(sent), payload);
      }
    });
  }

  test('a key that would make the secret guessable is refused', () async {
    final handshake = NoiseHandshake(
      pattern: NoisePattern.xx,
      initiator: false,
      key: await NoiseKey.generate(),
      prologue: const [],
    );
    await handshake.read(Uint8List(32));
    await expectLater(handshake.write(), throwsA(isA<NoiseException>()));
  });
}
