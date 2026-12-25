import 'dart:async';
import 'dart:io';

import 'package:nsd/nsd.dart' as nsd;

import '../host.dart';
import 'secure_link.dart';

const _service = '_nightmonitor._tcp';
const _again = Duration(seconds: 3);
const _scanAfter = Duration(seconds: 4);
const _scanEvery = Duration(minutes: 1);
const _outsideAfter = Duration(seconds: 5);
const _mostCalls = 8;
const _giveUpAfter = Duration(seconds: 12);

/// Stands among the addresses for a call through the family's server.
const outsidePlace = 'outside';

/// Enough to tell two nursery phones apart, and too little to be mistaken for
/// proof. Only the handshake proves who answers.
String _nameOf(String nurseryKey) => nurseryKey
    .replaceAll(RegExp('[^A-Za-z0-9]'), '')
    .substring(0, 12)
    .toLowerCase();

/// Tells the home Wi-Fi where the nursery phone is, with multicast DNS. That
/// needs no internet and no server.
class NurseryAnnouncer {
  NurseryAnnouncer({required this.host, required this.nurseryKey});

  final Host host;
  final String nurseryKey;
  Future<nsd.Registration?>? _registration;

  void start() => _registration ??= _register();

  Future<nsd.Registration?> _register() async {
    try {
      return await nsd.register(
        nsd.Service(name: _nameOf(nurseryKey), type: _service, port: linkPort),
      );
    } catch (error) {
      // The parent phone has other ways to look.
      await host.log('announce_error', {'error': '$error'});
      return null;
    }
  }

  Future<void> stop() async {
    final registration = await _registration;
    _registration = null;
    if (registration == null) return;
    try {
      await nsd.unregister(registration);
    } catch (error) {
      await host.log('announce_error', {'error': '$error'});
    }
  }
}

/// Finds the nursery phone again after the router gave it a new address.
///
/// It names places to try: first where the phone was last time, then what
/// multicast DNS says, and when both are silent every address of the home
/// network. The last one is slow, but works where a router or a phone drops
/// multicast.
class NurseryFinder {
  NurseryFinder({
    required this.host,
    required this.nurseryKey,
    this.last,
    this.canCallOutside,
  });

  final Host host;
  final String nurseryKey;

  /// Where the phone was the last time.
  String? last;

  /// Whether there is a server to try when the home network has no answer.
  final bool Function()? canCallOutside;
  final _sinceScan = Stopwatch();

  /// The same address may come more than once. Ends when it has run out of
  /// ideas, and stops looking when nobody listens any more.
  Stream<String> places() {
    late final StreamController<String> found;
    final timers = <Timer>[];
    nsd.Discovery? discovery;
    var over = false;

    void add(String address) {
      if (!over) found.add(address);
    }

    /// At once on the mobile network. On a Wi-Fi this may be home, where the
    /// call must not come to depend on the internet.
    Future<void> goOutside() async {
      if (!(canCallOutside?.call() ?? false)) return;
      final atHome = (await localAddresses()).any(isHomeAddress);
      if (over) return;
      timers.add(
        Timer(atHome ? _outsideAfter : Duration.zero, () {
          add(outsidePlace);
          timers.add(Timer.periodic(_again, (_) => add(outsidePlace)));
        }),
      );
    }

    void repeatLast() {
      if (last case final address?) add(address);
    }

    Future<void> end() async {
      if (over) return;
      over = true;
      for (final timer in timers) {
        timer.cancel();
      }
      if (discovery case final running?) {
        try {
          await nsd.stopDiscovery(running);
        } catch (error) {
          await host.log('discover_error', {'error': '$error'});
        }
      }
    }

    Future<void> discover() async {
      try {
        final running = await nsd.startDiscovery(
          _service,
          ipLookupType: nsd.IpLookupType.v4,
        );
        if (over) return await nsd.stopDiscovery(running);
        discovery = running;
        void look(nsd.Service service) {
          // A phone that restarted may be announced as "name (2)".
          if (!(service.name ?? '').startsWith(_nameOf(nurseryKey))) return;
          // Anyone on the Wi-Fi can announce anything.
          for (final address
              in service.addresses ?? const <InternetAddress>[]) {
            if (isHomeAddress(address.address)) add(address.address);
          }
        }

        running.services.forEach(look);
        running.addServiceListener((service, status) {
          if (status == nsd.ServiceStatus.found) look(service);
        });
      } catch (error) {
        await host.log('discover_error', {'error': '$error'});
      }
    }

    Future<void> scan() async {
      if (_sinceScan.isRunning && _sinceScan.elapsed < _scanEvery) return;
      _sinceScan
        ..reset()
        ..start();
      final own = await localAddresses();
      await host.log('scan_network');
      await for (final address in scanNetworks(own)) {
        if (over) return;
        add(address);
      }
    }

    found = StreamController<String>(
      onListen: () {
        repeatLast();
        timers
          ..add(Timer.periodic(_again, (_) => repeatLast()))
          ..add(Timer(_scanAfter, () => unawaited(scan().catchError((_) {}))))
          ..add(
            Timer(_giveUpAfter, () {
              unawaited(end());
              unawaited(found.close());
            }),
          );
        unawaited(discover());
        unawaited(goOutside().catchError((_) {}));
      },
      onCancel: end,
    );
    return found.stream;
  }
}

/// The addresses in the home networks of [own] where something answers on the
/// app's port. Only private networks, 254 addresses each.
Stream<String> scanNetworks(
  List<String> own, {
  int port = linkPort,
  Duration patience = const Duration(milliseconds: 800),
}) async* {
  final networks = {
    for (final address in own)
      if (isHomeAddress(address))
        address.substring(0, address.lastIndexOf('.')),
  };
  for (final network in networks) {
    for (var first = 1; first < 255; first += 64) {
      final batch = await Future.wait([
        for (var i = first; i < first + 64 && i < 255; i++)
          if (!own.contains('$network.$i'))
            _answers('$network.$i', port, patience),
      ]);
      yield* Stream.fromIterable(batch.nonNulls);
    }
  }
}

Future<String?> _answers(String address, int port, Duration patience) async {
  try {
    final socket = await Socket.connect(address, port, timeout: patience);
    socket.destroy();
    return address;
  } on SocketException {
    return null;
  }
}

bool isHomeAddress(String address) =>
    RegExp(r'^(10|192\.168|172\.(1[6-9]|2\d|3[01]))\.').hasMatch(address);

/// This phone's addresses on Wi-Fi, a cable, or a network it makes itself. Never those on
/// the mobile network, which no phone at home could use.
Future<List<String>> localAddresses() async => [
  for (final interface in await NetworkInterface.list(
    type: InternetAddressType.IPv4,
  ))
    if (RegExp('^(wl|swlan|ap|p2p|en|eth|bridge)').hasMatch(interface.name))
      for (final address in interface.addresses) address.address,
];

/// This phone's addresses on the private network that it makes itself.
Future<List<String>> ownNetworkAddresses() async => [
  for (final interface in await NetworkInterface.list(
    type: InternetAddressType.IPv4,
  ))
    if (interface.name.startsWith('p2p'))
      for (final address in interface.addresses) address.address,
];

/// Whether two addresses look like the same home network. Homes nearly always
/// give out addresses that differ in the last number only.
bool onSameNetwork(String a, String b) =>
    a.substring(0, a.lastIndexOf('.') + 1) ==
    b.substring(0, b.lastIndexOf('.') + 1);

/// Calls every place, and keeps the first where the right phone answers.
Future<(String, SecureLink)> callNursery(
  Stream<String> places,
  Future<SecureLink> Function(String address) call,
) {
  final result = Completer<(String, SecureLink)>();
  final calling = <String>{};
  Object? lastError;
  var ended = false;
  late final StreamSubscription<String> looking;

  void check() {
    if (ended && calling.isEmpty && !result.isCompleted) {
      result.completeError(
        lastError ?? const SocketException('The nursery phone is not here'),
      );
    }
  }

  Future<void> tryPlace(String address) async {
    if (result.isCompleted || calling.length >= _mostCalls) return;
    if (!calling.add(address)) return;
    try {
      final link = await call(address);
      if (result.isCompleted) {
        await link.close();
      } else {
        result.complete((address, link));
        unawaited(looking.cancel());
      }
    } catch (error) {
      lastError = error;
    } finally {
      calling.remove(address);
      check();
    }
  }

  looking = places.listen(
    (address) => unawaited(tryPlace(address)),
    onDone: () {
      ended = true;
      check();
    },
  );
  return result.future;
}
