import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'noise.dart';
import 'pairing_code.dart';

const linkPort = 47800;
const _within = Duration(seconds: 5);
const _maxFrame = 65535;
const _maxHandshakeFrame = 512;

/// A phone's public key as text, which is also how the app names a phone.
String phoneKeyText(List<int> public) =>
    base64Url.encode(public).replaceAll('=', '');

bool isPhoneKey(String text) => RegExp(r'^[A-Za-z0-9_-]{43}$').hasMatch(text);

/// What a connection is for. Sent first, in the clear, and then covered by the
/// handshake, so changing it on the way breaks the handshake.
enum LinkPurpose {
  /// Two phones that already know each other's key.
  session(1, NoisePattern.xx),

  /// A new phone, which has to know the code on the nursery screen.
  pairing(2, NoisePattern.xxPsk3);

  const LinkPurpose(this.byte, this.pattern);

  final int byte;
  final NoisePattern pattern;

  List<int> get prologue => utf8.encode('nightmonitor link 2|$name');
}

/// Bytes to and from another phone, in order. Nobody on the way is trusted.
abstract interface class Line {
  /// Ends when the other side hangs up. Listened to once.
  Stream<Uint8List> get incoming;

  void add(List<int> bytes);

  /// Completes when what was added has left this phone.
  Future<void> flush();

  void close();
}

/// Straight to the other phone, over the home network.
class _SocketLine implements Line {
  _SocketLine(this._socket) {
    _socket.setOption(SocketOption.tcpNoDelay, true);
    // Reported by whoever reads next.
    unawaited(_socket.done.then((_) {}, onError: (_) {}));
  }

  final Socket _socket;

  @override
  Stream<Uint8List> get incoming => _socket;

  @override
  void add(List<int> bytes) => _socket.add(bytes);

  @override
  Future<void> flush() => _socket.flush();

  @override
  void close() => _socket.destroy();
}

/// An encrypted connection to a phone that has proven its key.
class SecureLink {
  SecureLink._(this._frames, this.purpose, this.peer, NoiseHandshake done)
    : _ciphers = done.split();

  /// Calls the nursery phone.
  ///
  /// Throws a [SocketException] or [TimeoutException] when nothing answers,
  /// and a [NoiseException] when the answer is not from the phone we want.
  static Future<SecureLink> call(
    String address, {
    required NoiseKey key,
    String? nurseryKey,
    String? code,
    int port = linkPort,
  }) async => callOver(
    _SocketLine(await Socket.connect(address, port, timeout: _within)),
    key: key,
    nurseryKey: nurseryKey,
    code: code,
  );

  /// The same over a [line] that is already open, which it closes on an error.
  static Future<SecureLink> callOver(
    Line line, {
    required NoiseKey key,
    String? nurseryKey,
    String? code,
  }) async {
    final purpose = code == null ? LinkPurpose.session : LinkPurpose.pairing;
    if (purpose == LinkPurpose.session && nurseryKey == null) {
      throw ArgumentError('A session needs a phone to look for');
    }
    final frames = _Frames(line);
    return _closingOnError(frames, () async {
      final noise = NoiseHandshake(
        pattern: purpose.pattern,
        initiator: true,
        key: key,
        prologue: purpose.prologue,
        secret: code == null ? null : pairingSecret(code),
      );
      frames.add([purpose.byte, ...await noise.write()]);
      await noise.read(await frames.next(_maxHandshakeFrame));
      final peer = phoneKeyText(noise.remoteKey!);
      // Before this phone says who it is.
      if (nurseryKey != null && peer != nurseryKey) {
        throw const NoiseException('Another phone answered');
      }
      frames.add(await noise.write());
      return SecureLink._(frames, purpose, peer, noise);
    });
  }

  /// Answers a call. [code] is the one on the screen now, if there is one.
  ///
  /// The caller has proven [peer], and for [LinkPurpose.pairing] the code.
  /// Whether [peer] may listen is still to be decided.
  static Future<SecureLink> answer(
    Socket socket, {
    required NoiseKey key,
    String? code,
  }) => answerOver(_SocketLine(socket), key: key, code: code);

  /// The same over a [line] that is already open, which it closes on an error.
  static Future<SecureLink> answerOver(
    Line line, {
    required NoiseKey key,
    String? code,
  }) {
    final frames = _Frames(line);
    return _closingOnError(frames, () async {
      final first = await frames.next(_maxHandshakeFrame);
      final purpose = LinkPurpose.values
          .where((it) => first.isNotEmpty && it.byte == first.first)
          .firstOrNull;
      if (purpose == null) throw const NoiseException('Unknown greeting');
      if (purpose == LinkPurpose.pairing && code == null) {
        throw const NoiseException('No code on the screen');
      }
      final noise = NoiseHandshake(
        pattern: purpose.pattern,
        initiator: false,
        key: key,
        prologue: purpose.prologue,
        secret: purpose == LinkPurpose.pairing ? pairingSecret(code!) : null,
      );
      await noise.read(Uint8List.sublistView(first, 1));
      frames.add(await noise.write());
      await noise.read(await frames.next(_maxHandshakeFrame));
      return SecureLink._(
        frames,
        purpose,
        phoneKeyText(noise.remoteKey!),
        noise,
      );
    });
  }

  static Future<SecureLink> _closingOnError(
    _Frames frames,
    Future<SecureLink> Function() shake,
  ) async {
    try {
      return await shake().timeout(_within);
    } catch (_) {
      frames.close();
      rethrow;
    }
  }

  final _Frames _frames;
  final LinkPurpose purpose;

  /// The other phone's key.
  final String peer;
  final ({NoiseCipher send, NoiseCipher receive}) _ciphers;
  Future<void> _sending = Future.value();
  bool _closing = false;

  /// Messages go out in the order of the calls. Once [close] is called they go
  /// nowhere.
  Future<void> send(Map<String, dynamic> message) async {
    // The socket takes nothing more while it empties what is waiting.
    if (_closing) return;
    await (_sending = _sending.then((_) async {
      final sealed = await _ciphers.send.encrypt(
        utf8.encode(jsonEncode(message)),
      );
      _frames.add(sealed);
    }));
  }

  /// Ends when the other phone hangs up, and throws a [NoiseException] at the
  /// first message that is not from it.
  Stream<Map<String, dynamic>> get messages async* {
    while (true) {
      final Uint8List frame;
      try {
        frame = await _frames.next(_maxFrame);
      } on SocketException {
        return;
      }
      final text = await _ciphers.receive.decrypt(frame);
      yield jsonDecode(utf8.decode(text)) as Map<String, dynamic>;
    }
  }

  /// Sends what is waiting, then hangs up.
  Future<void> close() async {
    _closing = true;
    try {
      await _sending;
      await _frames.flush();
    } catch (_) {
      // It is being closed either way.
    }
    _frames.close();
  }
}

/// Messages on a [Line], each after its length in two bytes.
class _Frames {
  _Frames(this._line) : _chunks = StreamIterator(_line.incoming);

  final Line _line;
  final StreamIterator<Uint8List> _chunks;
  Uint8List _rest = Uint8List(0);
  bool _closed = false;

  void add(List<int> message) {
    if (_closed) return;
    if (message.length > _maxFrame) throw ArgumentError('Message too long');
    _line.add([message.length >> 8, message.length & 0xff, ...message]);
  }

  Future<void> flush() => _line.flush().timeout(const Duration(seconds: 1));

  /// Never holds more than [limit] bytes and one chunk, whoever is calling.
  Future<Uint8List> next(int limit) async {
    final [high, low] = await _take(2);
    final length = high << 8 | low;
    if (length > limit) throw const NoiseException('Message too long');
    return _take(length);
  }

  Future<Uint8List> _take(int length) async {
    final taken = BytesBuilder(copy: false);
    while (true) {
      final missing = length - taken.length;
      if (_rest.length >= missing) {
        taken.add(Uint8List.sublistView(_rest, 0, missing));
        _rest = Uint8List.sublistView(_rest, missing);
        return taken.takeBytes();
      }
      taken.add(_rest);
      _rest = Uint8List(0);
      if (_closed || !await _chunks.moveNext()) {
        throw const SocketException.closed();
      }
      _rest = _chunks.current;
    }
  }

  void close() {
    _closed = true;
    _line.close();
  }
}
