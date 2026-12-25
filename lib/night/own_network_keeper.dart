import '../host.dart';
import '../pairing/finder.dart';
import '../pairing/own_network.dart';
import '../pairing/paired_phones.dart';
import '../setup/model.dart';
import '../setup/services.dart';
import '../trouble.dart';
import 'settings.dart';

/// Lets the phones do without any Wi-Fi around: the nursery phone makes a small
/// network of its own, and the parent phones join it.
///
/// The system keeps the network alive from here on, also during the night.
/// Nothing here can postpone the alarm, which only heartbeats do.
class OwnNetworkKeeper implements OwnNetworkDesk {
  OwnNetworkKeeper({
    required this.host,
    required this.phones,
    required this.settings,
  });

  final Host host;
  final PairedPhones phones;
  final Settings settings;

  /// Told after [join], for a call that is still looking elsewhere.
  void Function()? onJoined;

  /// The nursery phone's address there, on a phone that joined.
  String? nursery;

  /// The network this phone makes, or is on, now.
  OwnNetwork? get current => _current;
  OwnNetwork? _current;

  @override
  bool get inUse => _current != null;

  @override
  Future<NetworkQuestion?> question() => host.networkQuestion();

  /// On the nursery phone. Throws a [TroubleException] when it can't.
  @override
  Future<void> make({bool mayAsk = true}) async {
    final own = await phones.ownNetwork();
    await _expect(
      await host.makeNetwork(own.name, own.password, mayAsk: mayAsk),
      otherwise: Trouble.networkFailed,
    );
    _current = own;
    await settings.saveWithoutWifi(true);
  }

  @override
  bool get canJoin =>
      host.canMakeNetwork &&
      phones.role == PhoneRole.parent &&
      phones.network != null;

  @override
  String? get name => (_current ?? phones.network)?.name;

  @override
  Future<void> join() async {
    await joinTo(phones.network!);
    onJoined?.call();
  }

  /// On a parent phone. Throws a [TroubleException] when it can't.
  Future<void> joinTo(OwnNetwork network) async {
    final (answer, address) = await host.joinNetwork(
      network.name,
      network.password,
    );
    await _expect(answer, otherwise: Trouble.notJoined);
    _current = network;
    nursery = address;
    await settings.saveWithoutWifi(true);
  }

  Future<void> _expect(
    NetworkAnswer answer, {
    required Trouble otherwise,
  }) async {
    if (answer == NetworkAnswer.ready) return;
    _current = null;
    nursery = null;
    throw TroubleException(switch (answer) {
      NetworkAnswer.wifiOff => Trouble.wifiOff,
      NetworkAnswer.notAllowed => Trouble.networkNotAllowed,
      _ => otherwise,
    }, answer.name);
  }

  Future<void> leave() async {
    _current = null;
    nursery = null;
    await host.leaveNetwork();
  }

  /// A call that arrived over an ordinary Wi-Fi shows that it is enough, so the
  /// next night starts without the private network again.
  Future<void> reached({required bool overOwn}) async {
    if (!overOwn && await settings.withoutWifi()) {
      await settings.saveWithoutWifi(false);
    }
  }

  /// Whether the parent phone found the nursery phone at [place] over the
  /// private network.
  bool isOwn(String place) =>
      nursery != null && isHomeAddress(place) && onSameNetwork(place, nursery!);
}
