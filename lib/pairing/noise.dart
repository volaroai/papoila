import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart' hide Hmac;

/// The Noise Protocol Framework, revision 34: https://noiseprotocol.org/noise.html
///
/// Only the two handshakes this app uses, with the section names of the
/// specification. Nothing here is of our own design, and the tests check it
/// against published test vectors. Curve25519 and ChaCha20-Poly1305 come from
/// `package:cryptography`, SHA-256 from `package:crypto`.
enum NoisePattern {
  /// Both sides prove a long-lived key. The caller decides whose key is good.
  xx('Noise_XX_25519_ChaChaPoly_SHA256', [
    ['e'],
    ['e', 'ee', 's', 'es'],
    ['s', 'se'],
  ]),

  /// The same, and both must also know a secret.
  xxPsk3('Noise_XXpsk3_25519_ChaChaPoly_SHA256', [
    ['e'],
    ['e', 'ee', 's', 'es'],
    ['s', 'se', 'psk'],
  ]);

  const NoisePattern(this.protocol, this.messages);

  final String protocol;
  final List<List<String>> messages;
}

const _keyLength = 32;
const _tagLength = 16;
final _curve = X25519();
final _cipher = Chacha20.poly1305Aead();
final _noBytes = Uint8List(0);

/// The other side is not who it should be, or somebody changed a message.
class NoiseException implements Exception {
  const NoiseException(this.reason);

  final String reason;

  @override
  String toString() => 'NoiseException: $reason';
}

/// A Curve25519 key pair.
class NoiseKey {
  NoiseKey._(this._pair, this.public);

  static Future<NoiseKey> generate() async => _of(await _curve.newKeyPair());

  static Future<NoiseKey> fromPrivate(List<int> private) async =>
      _of(await _curve.newKeyPairFromSeed(private));

  static Future<NoiseKey> _of(SimpleKeyPair pair) async => NoiseKey._(
    pair,
    Uint8List.fromList((await pair.extractPublicKey()).bytes),
  );

  final SimpleKeyPair _pair;
  final Uint8List public;

  Future<List<int>> private() => _pair.extractPrivateKeyBytes();

  Future<Uint8List> _dh(Uint8List remote) async {
    final shared = await _curve.sharedSecretKey(
      keyPair: _pair,
      remotePublicKey: SimplePublicKey(remote, type: KeyPairType.x25519),
    );
    final bytes = Uint8List.fromList(await shared.extractBytes());
    // Only a malformed key gives this, and it would make the result guessable.
    if (bytes.every((byte) => byte == 0)) {
      throw const NoiseException('Invalid public key');
    }
    return bytes;
  }
}

/// CipherState, section 5.1. A nonce is never used twice, because each one
/// comes from a counter and each direction has a key of its own.
class NoiseCipher {
  NoiseCipher._(List<int> key) : _key = SecretKey(key);

  final SecretKey _key;
  int _n = 0;

  Uint8List _nonce() {
    final nonce = Uint8List(12);
    ByteData.sublistView(nonce).setUint64(4, _n++, Endian.little);
    return nonce;
  }

  Future<Uint8List> encrypt(List<int> text, {List<int> ad = const []}) async {
    final box = await _cipher.encrypt(
      text,
      secretKey: _key,
      nonce: _nonce(),
      aad: ad,
    );
    return Uint8List.fromList([...box.cipherText, ...box.mac.bytes]);
  }

  Future<Uint8List> decrypt(Uint8List data, {List<int> ad = const []}) async {
    final end = data.length - _tagLength;
    if (end < 0) throw const NoiseException('Message too short');
    try {
      return Uint8List.fromList(
        await _cipher.decrypt(
          SecretBox(
            Uint8List.sublistView(data, 0, end),
            nonce: _nonce(),
            mac: Mac(Uint8List.sublistView(data, end)),
          ),
          secretKey: _key,
          aad: ad,
        ),
      );
    } on SecretBoxAuthenticationError {
      throw const NoiseException('Message not from the other phone');
    }
  }
}

/// HandshakeState and SymmetricState, sections 5.2 and 5.3.
class NoiseHandshake {
  NoiseHandshake({
    required this.pattern,
    required this.initiator,
    required NoiseKey key,
    required List<int> prologue,
    List<int>? secret,
    NoiseKey? ephemeralForTest,
  }) : _s = key,
       _psk = secret,
       _e = ephemeralForTest,
       assert((pattern == NoisePattern.xxPsk3) == (secret != null)),
       assert(secret == null || secret.length == _keyLength) {
    final name = ascii.encode(pattern.protocol);
    // A name that fits in a hash is used as it is, a longer one is hashed.
    _h = _ck = name.length <= _keyLength
        ? (Uint8List(_keyLength)..setAll(0, name))
        : Uint8List.fromList(sha256.convert(name).bytes);
    _mixHash(prologue);
  }

  final NoisePattern pattern;
  final bool initiator;
  final NoiseKey _s;
  final List<int>? _psk;
  NoiseKey? _e;
  Uint8List? _rs;
  Uint8List? _re;
  late Uint8List _ck;
  late Uint8List _h;
  NoiseCipher? _cipherState;
  int _next = 0;

  bool get _myTurn => _next.isEven == initiator;
  bool get isDone => _next == pattern.messages.length;

  /// The key the other side has proven to hold. Null until it has.
  Uint8List? get remoteKey => _rs;
  Uint8List get hash => _h;

  void _mixHash(List<int> data) =>
      _h = Uint8List.fromList(sha256.convert([..._h, ...data]).bytes);

  List<Uint8List> _hkdf(List<int> input, int outputs) {
    final mac = Hmac(sha256, Hmac(sha256, _ck).convert(input).bytes);
    final result = <Uint8List>[];
    var last = _noBytes;
    for (var i = 1; i <= outputs; i++) {
      last = Uint8List.fromList(mac.convert([...last, i]).bytes);
      result.add(last);
    }
    return result;
  }

  void _mixKey(List<int> input) {
    final [ck, k] = _hkdf(input, 2);
    _ck = ck;
    _cipherState = NoiseCipher._(k);
  }

  void _mixKeyAndHash(List<int> input) {
    final [ck, h, k] = _hkdf(input, 3);
    _ck = ck;
    _mixHash(h);
    _cipherState = NoiseCipher._(k);
  }

  Future<Uint8List> _seal(List<int> text) async {
    final sealed =
        await _cipherState?.encrypt(text, ad: _h) ?? Uint8List.fromList(text);
    _mixHash(sealed);
    return sealed;
  }

  Future<Uint8List> _open(Uint8List data) async {
    final text = await _cipherState?.decrypt(data, ad: _h) ?? data;
    _mixHash(data);
    return text;
  }

  Future<void> _mixToken(String token) async {
    switch (token) {
      case 'ee':
        _mixKey(await _e!._dh(_re!));
      // The first letter is the initiator's key, the second the responder's.
      case 'es':
        _mixKey(await (initiator ? _e!._dh(_rs!) : _s._dh(_re!)));
      case 'se':
        _mixKey(await (initiator ? _s._dh(_re!) : _e!._dh(_rs!)));
      case 'psk':
        _mixKeyAndHash(_psk!);
    }
  }

  void _mixEphemeral(Uint8List public) {
    _mixHash(public);
    if (_psk != null) _mixKey(public);
  }

  Future<Uint8List> write([List<int> payload = const []]) async {
    if (isDone || !_myTurn) throw StateError('Not our turn to write');
    final message = BytesBuilder();
    for (final token in pattern.messages[_next]) {
      switch (token) {
        case 'e':
          final e = _e ??= await NoiseKey.generate();
          message.add(e.public);
          _mixEphemeral(e.public);
        case 's':
          message.add(await _seal(_s.public));
        default:
          await _mixToken(token);
      }
    }
    message.add(await _seal(payload));
    _next++;
    return message.toBytes();
  }

  Future<Uint8List> read(Uint8List message) async {
    if (isDone || _myTurn) throw StateError('Not our turn to read');
    var at = 0;
    Uint8List take(int length) {
      if (message.length < at + length) {
        throw const NoiseException('Message too short');
      }
      return Uint8List.sublistView(message, at, at += length);
    }

    Uint8List? claimed;
    for (final token in pattern.messages[_next]) {
      switch (token) {
        case 'e':
          _re = take(_keyLength);
          _mixEphemeral(_re!);
        case 's':
          claimed = _rs = await _open(take(_keyLength + _tagLength));
        default:
          await _mixToken(token);
      }
    }
    // A key counts only once this last check shows that its owner is there.
    _rs = null;
    final payload = await _open(Uint8List.sublistView(message, at));
    _rs = claimed;
    _next++;
    return payload;
  }

  /// One cipher for each direction, once the handshake is done.
  ({NoiseCipher send, NoiseCipher receive}) split() {
    if (!isDone) throw StateError('The handshake is not done');
    final [first, second] = _hkdf(_noBytes, 2);
    final toResponder = NoiseCipher._(first);
    final toInitiator = NoiseCipher._(second);
    return initiator
        ? (send: toResponder, receive: toInitiator)
        : (send: toInitiator, receive: toResponder);
  }
}
