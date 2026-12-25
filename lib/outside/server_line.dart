import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../pairing/secure_link.dart';
import 'ticket.dart';

const _dialWithin = Duration(seconds: 8);

/// A phone that left a network without a word is noticed after twice this.
const _pingEvery = Duration(seconds: 20);

extension Sending on WebSocket {
  /// Once a line is closing, what is sent goes nowhere. The other side can
  /// close it at any moment, and [readyState] says so too late to ask first.
  void send(Object message) {
    try {
      add(message);
    } on StateError {
      // Whoever reads from the line sees it end.
    }
  }
}

Future<WebSocket> dialServer(
  Uri address,
  String family, {
  required String token,
  String? setupCode,
}) async {
  var late = false;
  final dialling =
      WebSocket.connect(
        '${address.replace(scheme: address.scheme == 'https' ? 'wss' : 'ws', path: '/v1/family/$family')}',
        headers: {'Authorization': 'Bearer $token', 'X-Setup-Code': ?setupCode},
        // Nothing that is encrypted gets any smaller.
        compression: CompressionOptions.compressionOff,
      ).then((socket) {
        if (late) unawaited(socket.close());
        return socket..pingInterval = _pingEvery;
      });
  try {
    return await dialling.timeout(_dialWithin);
  } on TimeoutException {
    late = true;
    unawaited(dialling.then((_) {}, onError: (_) {}));
    rethrow;
  }
}

/// What the server sent for WebRTC to use, with anything odd left out.
List<Map<String, dynamic>> iceServersOf(Object? json) => [
  if (json is List)
    for (final server in json)
      if (server is Map && server['urls'] is List)
        {
          'urls': [
            for (final url in server['urls'] as List)
              // Browsers block port 53, and some networks tamper with it.
              if (url is String && !RegExp(r':53(\?|$)').hasMatch(url)) url,
          ],
          'username': ?server['username'] as String?,
          'credential': ?server['credential'] as String?,
        },
];

/// A parent phone's line to the nursery phone through the family's server.
class ServerLine implements Line {
  ServerLine._(this._socket, this._messages, this.iceServers);

  /// Throws a [WebSocketException] when the server says no, or that the nursery
  /// phone is not there.
  static Future<ServerLine> dial(OutsideTicket ticket) async {
    final socket = await dialServer(
      ticket.address,
      ticket.family,
      token: ticket.token,
    );
    final messages = StreamIterator<dynamic>(socket);
    try {
      if (!await messages.moveNext().timeout(_dialWithin)) {
        throw const SocketException.closed();
      }
      final hello = jsonDecode(messages.current as String) as Map;
      return ServerLine._(socket, messages, iceServersOf(hello['iceServers']));
    } catch (_) {
      unawaited(socket.close());
      rethrow;
    }
  }

  final WebSocket _socket;
  final StreamIterator<dynamic> _messages;

  /// For this call only. The relay among them forgets it after a day.
  final List<Map<String, dynamic>> iceServers;

  @override
  Stream<Uint8List> get incoming async* {
    while (await _messages.moveNext()) {
      if (_messages.current case final Uint8List bytes) yield bytes;
    }
  }

  @override
  void add(List<int> bytes) => _socket.send(bytes);

  /// The socket sends in order, and says nothing about when.
  @override
  Future<void> flush() async {}

  @override
  void close() => unawaited(_socket.close().catchError((_) {}));

  void reportRelayed(int bytes) => _socket.send(jsonEncode({'relayed': bytes}));
}
