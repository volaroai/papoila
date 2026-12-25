import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../outside/ticket.dart';
import '../setup/model.dart';
import 'noise.dart';
import 'own_network.dart';

/// A phone this one has exchanged keys with.
class KnownPhone {
  const KnownPhone({required this.key, required this.name});

  factory KnownPhone.fromJson(Map<String, dynamic> json) =>
      KnownPhone(key: json['key'] as String, name: json['name'] as String);

  /// Another phone chose this name, so it only gets to be short and plain.
  factory KnownPhone.introduced({required String key, required Object? name}) {
    final plain = (name is String ? name : '')
        .replaceAll(RegExp(r'[\p{C}\s]+', unicode: true), ' ')
        .trim();
    final short = String.fromCharCodes(plain.runes.take(30));
    return KnownPhone(key: key, name: short.isEmpty ? '?' : short);
  }

  /// Its public key, which is what makes it this phone and no other.
  final String key;
  final String name;

  Map<String, dynamic> toJson() => {'key': key, 'name': name};
}

/// This phone's own key and the phones it trusts, kept across restarts.
///
/// Everything is in one record in the system's protected storage, so it can
/// never be half written.
class PairedPhones extends ChangeNotifier {
  static const _storage = FlutterSecureStorage(
    // The default erases everything after one failed read.
    aOptions: AndroidOptions(resetOnError: false),
    // Never in a backup or on another phone, and readable while locked.
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
  );
  static const _record = 'paired_phones';

  NoiseKey? _key;
  PhoneRole? _role;
  List<KnownPhone> _others = const [];
  OutsideServer? _server;
  OutsideTicket? _ticket;
  OwnNetwork? _network;
  Future<void> _changing = Future.value();

  /// What this phone does. Null until it is paired.
  PhoneRole? get role => _others.isEmpty ? null : _role;

  /// The parent phones, or on a parent phone the one nursery phone.
  List<KnownPhone> get others => List.unmodifiable(_others);

  /// On the nursery phone, the server that lets parents listen from outside
  /// home. It goes with the last paired phone.
  OutsideServer? get server => _server;

  /// The same on a parent phone, as the nursery phone gave it.
  OutsideTicket? get ticket => _ticket;

  /// The network that the nursery phone makes where there is no Wi-Fi. On a
  /// parent phone null until the nursery phone has told it.
  OwnNetwork? get network => _network;

  bool knows(String key) => _others.any((phone) => phone.key == key);

  /// An iPhone keeps protected storage when an app is deleted. A new
  /// installation must not bring old access back.
  Future<void> load({required bool newInstallation}) async {
    if (newInstallation) await _storage.delete(key: _record);
    final text = await _storage.read(key: _record);
    if (text == null) return;
    final Map<String, dynamic> record;
    try {
      record = jsonDecode(text) as Map<String, dynamic>;
    } on FormatException {
      // The original names the text, which holds the key, and errors are logged.
      throw const FormatException('The record of paired phones is damaged');
    }
    _key = await NoiseKey.fromPrivate(base64.decode(record['own'] as String));
    _role = PhoneRole.values.byName(record['role'] as String);
    _others = [
      for (final phone in record['others'] as List)
        KnownPhone.fromJson(phone as Map<String, dynamic>),
    ];
    _server = switch (record['server']) {
      final String link => OutsideServer.parse(link),
      _ => null,
    };
    _ticket = OutsideTicket.fromJson(record['ticket']);
    _network = OwnNetwork.parse(record['network']);
    notifyListeners();
  }

  /// This phone's key. It is made here, and the private half never leaves.
  Future<NoiseKey> key() async => _key ??= await NoiseKey.generate();

  /// On the nursery phone, its own network. Made once, and kept with the first
  /// phone that is paired.
  Future<OwnNetwork> ownNetwork() async {
    if (_network case final made?) return made;
    final made = _network = OwnNetwork.random();
    if (role == PhoneRole.nursery) {
      await _change(
        () => _save(_role!, _others, server: _server, network: made),
      );
    }
    return made;
  }

  /// On a parent phone, what the nursery phone said.
  Future<void> setNetwork(OwnNetwork network) => _change(() async {
    if (role != PhoneRole.parent || network == _network) return;
    await _save(_role!, _others, ticket: _ticket, network: network);
  });

  /// One change at a time. Several phones may ask for one at once, and a name
  /// that is being saved must not bring back a phone that is being removed.
  Future<void> _change(Future<void> Function() change) {
    final done = _changing.then((_) => change());
    _changing = done.then((_) {}, onError: (_) {});
    return done;
  }

  /// Remembers [phone]. A nursery phone can know several parents, a parent
  /// phone knows one nursery. A phone that changes sides starts afresh.
  ///
  /// A parent phone may have learnt the nursery phone's [network] from the code.
  Future<void> add(PhoneRole role, KnownPhone phone, {OwnNetwork? network}) =>
      _change(
        () => _save(
          role,
          [
            if (role == PhoneRole.nursery && _role == role)
              ..._others.where((other) => other.key != phone.key),
            phone,
          ],
          server: _role == role ? _server : null,
          // Another nursery phone has another family, and gives its own.
          ticket: knows(phone.key) ? _ticket : null,
          // A phone that was a parent phone knows another phone's network. One
          // that is not paired yet may have made its own a moment ago.
          network:
              network ??
              (switch (role) {
                    PhoneRole.nursery => this.role != PhoneRole.parent,
                    PhoneRole.parent => knows(phone.key),
                  }
                  ? _network
                  : null),
        ),
      );

  Future<void> setServer(OutsideServer? server) => _change(() async {
    if (role != PhoneRole.nursery) throw StateError('Not a nursery phone');
    await _save(_role!, _others, server: server, network: _network);
  });

  Future<void> setTicket(OutsideTicket? ticket) => _change(() async {
    if (role != PhoneRole.parent || ticket == _ticket) return;
    await _save(_role!, _others, ticket: ticket, network: _network);
  });

  /// Two phones of the same model introduce themselves with the same name.
  Future<void> rename(String key, String name) => _change(() async {
    if (!knows(key)) throw StateError('Not a paired phone');
    await _save(
      _role!,
      [
        for (final phone in _others)
          phone.key == key
              ? KnownPhone.introduced(key: key, name: name)
              : phone,
      ],
      server: _server,
      ticket: _ticket,
      network: _network,
    );
  });

  /// Returns once the phone is gone from storage as well.
  Future<void> forget(String key) => _change(() async {
    final left = _others.where((phone) => phone.key != key).toList();
    if (left.isNotEmpty) {
      return _save(_role!, left, server: _server, network: _network);
    }
    await _storage.delete(key: _record);
    // A new key makes this phone a stranger to the nursery phone, which may
    // still remember it. A nursery phone keeps its own until it restarts, as
    // it may be listening with it right now, and turns away by itself.
    if (_role == PhoneRole.parent) _key = null;
    _role = null;
    _others = const [];
    _server = null;
    _ticket = null;
    _network = null;
    notifyListeners();
  });

  Future<void> _save(
    PhoneRole role,
    List<KnownPhone> others, {
    OutsideServer? server,
    OutsideTicket? ticket,
    OwnNetwork? network,
  }) async {
    final own = await key();
    await _storage.write(
      key: _record,
      value: jsonEncode({
        'own': base64.encode(await own.private()),
        'role': role.name,
        'others': others,
        'server': ?server?.link,
        'ticket': ?ticket,
        'network': ?network?.text,
      }),
    );
    _role = role;
    _others = others;
    _server = server;
    _ticket = ticket;
    _network = network;
    notifyListeners();
  }
}
