import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import '../host.dart';
import '../link.dart';
import '../pairing/paired_phones.dart';
import '../pairing/secure_link.dart';
import '../setup/model.dart';
import 'server_line.dart';
import 'ticket.dart';

/// Keeps the nursery phone reachable through the family's server, and tells the
/// server who may call.
///
/// Nothing at home depends on it. When the server or the internet is gone, it
/// keeps trying in the background.
class OutsideDoor {
  OutsideDoor({
    required this.host,
    required this.phones,
    required this.names,
    required this.link,
  });

  final Host host;
  final PairedPhones phones;
  final FamilyNames names;
  final NurseryLink link;

  OutsideState get state => phones.server == null ? OutsideState.off : _state;
  OutsideState _state = OutsideState.connecting;
  bool _running = false;
  String? _using;
  String? _told;
  WebSocket? _socket;
  Completer<void> _wake = Completer();

  void start() {
    if (_running) return;
    _running = true;
    _using = phones.server?.link;
    phones.addListener(_changed);
    unawaited(_keepOpen());
  }

  void stop() {
    if (!_running) return;
    _running = false;
    phones.removeListener(_changed);
    _hangUp();
  }

  void _hangUp() {
    unawaited(_socket?.close().catchError((_) {}));
    if (!_wake.isCompleted) _wake.complete();
  }

  void _changed() {
    if (phones.server?.link == _using) {
      _tellGuests();
      return link.sendTickets();
    }
    _using = phones.server?.link;
    link.sendTickets();
    _hangUp();
  }

  void _tellGuests() {
    final socket = _socket;
    if (socket == null) return;
    final guests = jsonEncode({
      'guests': [
        for (final phone in phones.others)
          FamilyNames.hash(names.tokenOf(phone.key)),
      ],
    });
    // A new name for a phone is no news to the server.
    if (guests == _told) return;
    _told = guests;
    socket.send(guests);
  }

  Future<void> _keepOpen() async {
    final random = Random();
    var failures = 0;
    while (_running) {
      _wake = Completer();
      final server = phones.server;
      if (server == null) {
        await _wake.future;
        continue;
      }
      _state = OutsideState.connecting;
      final sinceOpen = Stopwatch();
      try {
        final socket = await dialServer(
          server.address,
          names.family,
          token: names.owner,
          setupCode: server.code,
        );
        if (!_running || phones.server?.link != server.link) {
          unawaited(socket.close());
          continue;
        }
        sinceOpen.start();
        _socket = socket;
        _told = null;
        _tellGuests();
        await _serve(socket);
      } catch (error) {
        _state =
            error is WebSocketException &&
                error.httpStatusCode == HttpStatus.unauthorized
            ? OutsideState.wrongCode
            : OutsideState.noServer;
        await host.log('outside_error', {'error': '$error'});
      } finally {
        _socket = null;
      }
      // A server that hangs up at once is not to be dialled all night.
      failures = sinceOpen.elapsed > const Duration(minutes: 1)
          ? 0
          : min(failures + 1, 6);
      if (!_running || phones.server?.link != server.link) {
        failures = 0;
        continue;
      }
      final wait = 1000 << failures;
      await Future.any([
        _wake.future,
        Future<void>.delayed(
          Duration(milliseconds: wait ~/ 2 + random.nextInt(wait)),
        ),
      ]);
    }
  }

  Future<void> _serve(WebSocket socket) async {
    final calls = <int, _Call>{};
    try {
      await for (final message in socket) {
        if (message is Uint8List && message.length >= 4) {
          final call = ByteData.sublistView(message).getUint32(0);
          calls[call]?._receive(Uint8List.sublistView(message, 4));
        } else if (message is String) {
          final news = jsonDecode(message) as Map<String, dynamic>;
          if (news case {'open': final int id}) {
            final call = calls[id] = _Call(id, socket);
            link.answerOutside(call, iceServersOf(news['iceServers']));
          } else if (news case {'closed': final int id}) {
            calls.remove(id)?._end();
          } else if (news.containsKey('guests')) {
            // From here on the server lets the paired phones call.
            if (_state != OutsideState.ready) {
              _state = OutsideState.ready;
              await host.log('outside_ready');
            }
          }
        }
      }
      await host.log('outside_closed', {'code': socket.closeCode});
    } finally {
      for (final call in calls.values) {
        call._end();
      }
    }
  }
}

/// One of the calls that share the nursery phone's line to the server.
class _Call implements Line {
  _Call(this._id, this._socket);

  final int _id;
  final WebSocket _socket;
  final _incoming = StreamController<Uint8List>();
  bool _closed = false;

  void _receive(Uint8List bytes) {
    if (!_closed) _incoming.add(bytes);
  }

  void _end() {
    if (_closed) return;
    _closed = true;
    unawaited(_incoming.close());
  }

  @override
  Stream<Uint8List> get incoming => _incoming.stream;

  @override
  void add(List<int> bytes) {
    if (_closed) return;
    final id = ByteData(4)..setUint32(0, _id);
    _socket.send([...id.buffer.asUint8List(), ...bytes]);
  }

  @override
  Future<void> flush() async {}

  @override
  void close() {
    if (_closed) return;
    _end();
    _socket.send(jsonEncode({'close': _id}));
  }
}
