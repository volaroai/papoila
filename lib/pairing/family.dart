import 'dart:async';
import 'dart:io';

import '../host.dart';
import '../link.dart';
import '../night/settings.dart';
import '../outside/door.dart';
import '../outside/server_line.dart';
import '../outside/ticket.dart';
import '../setup/model.dart';
import '../setup/services.dart';
import '../trouble.dart';
import 'finder.dart';
import 'own_network.dart';
import 'paired_phones.dart';
import 'pairing_code.dart';
import 'secure_link.dart';

const _tellEvery = Duration(seconds: 5);

/// Either side hangs up after this long without a word, so that a phone that
/// walked out of the Wi-Fi leaves no open code behind.
const _silentFor = Duration(seconds: 14);
const _codeLife = Duration(minutes: 10);

/// Hangs up on a phone that says nothing for too long. The line is closed
/// rather than abandoned, because only that ends a read that is under way.
class _Patience {
  _Patience(this._line) {
    renew();
  }

  final SecureLink _line;
  Timer? _timer;

  void renew() {
    end();
    _timer = Timer(_silentFor, () => unawaited(_line.close()));
  }

  void end() => _timer?.cancel();
}

/// Who may listen, on the nursery phone, which decides. It answers its own
/// screen and, through [serve], every paired phone that asks.
class NurseryFamily with RealWifi implements FamilyDesk {
  NurseryFamily({
    required this.host,
    required this.phones,
    required this.settings,
    required this.link,
    this.door,
    this.network,
  });

  @override
  final Host host;
  final PairedPhones phones;
  final Settings settings;

  /// Null while this phone is not listening. Then no code can work.
  final NurseryLink? Function() link;

  /// Null while this phone is not listening.
  final OutsideDoor? Function()? door;

  /// The network this phone makes itself, while it does.
  final OwnNetwork? Function()? network;
  Invitation? _own;

  @override
  bool get isSample => false;

  OutsideState get _outside => phones.server == null
      ? OutsideState.off
      : door?.call()?.state ?? OutsideState.asleep;

  Future<List<FamilyPhone>> _parents() async {
    final connected = link()?.connected ?? const <String>{};
    return [
      for (final phone in phones.others)
        FamilyPhone(
          id: phone.key,
          name: phone.name,
          role: PhoneRole.parent,
          connected: connected.contains(phone.key),
          lastUsed: await settings.seenAt(phone.key),
        ),
    ];
  }

  @override
  Stream<FamilyNews> watchPhones() => _repeating(() async {
    final parents = await _parents();
    return FamilyNews(
      [
        FamilyPhone(
          id: 'this',
          name: await host.phoneName(),
          role: PhoneRole.nursery,
          isThisPhone: true,
        ),
        ...parents,
      ],
      NurseryAnswer.given,
      outside: _outside,
    );
  });

  /// Says what [ask] finds, now, on every change, and every few seconds.
  Stream<T> _repeating<T>(Future<T> Function() ask) {
    late final StreamController<T> answers;
    Timer? timer;
    final link = this.link();
    Future<void> tell() async {
      try {
        final answer = await ask();
        if (!answers.isClosed) answers.add(answer);
      } catch (error, stack) {
        if (!answers.isClosed) answers.addError(error, stack);
      }
    }

    void changed() => unawaited(tell());
    answers = StreamController(
      onListen: () {
        phones.addListener(changed);
        link?.addListener(changed);
        timer = Timer.periodic(_tellEvery, (_) => changed());
        changed();
      },
      onCancel: () {
        timer?.cancel();
        phones.removeListener(changed);
        link?.removeListener(changed);
        unawaited(answers.close());
      },
    );
    return answers.stream;
  }

  Future<(Invitation, PairingInvitation)> _invite() async {
    final link = this.link();
    if (link == null) throw StateError('Not listening');
    final addresses = await localAddresses();
    if (addresses.isEmpty) throw const TroubleException(Trouble.noWifi);
    final words = PairingInvitation(
      code: newPairingCode(),
      addresses: addresses,
      nurseryKey: phoneKeyText(link.key.public),
      network: network?.call(),
    );
    final name = await host.phoneName();
    return (link.invite(words.code, name: name, life: _codeLife), words);
  }

  Future<void> _accept(Invitation? invitation) async {
    final newcomer = invitation?.newcomer;
    if (newcomer == null) throw StateError('Nobody scanned the code');
    await phones.add(PhoneRole.nursery, newcomer);
    await link()?.withdraw(invitation!);
  }

  @override
  Future<PairingCode> createPairingCode() async {
    final (invitation, words) = await _invite();
    _own = invitation;
    return _codeOf(words, DateTime.now().add(_codeLife));
  }

  @override
  Stream<PairedPhone> watchPairing(PairingCode code) =>
      _phoneOf(_own!.scanned.then((phone) => phone?.name));

  @override
  Future<void> acceptPhone() => _accept(_own);

  @override
  Future<void> cancelPairing() async {
    final own = _own;
    _own = null;
    if (own != null) await link()?.withdraw(own);
  }

  @override
  Future<void> renamePhone(String id, String name) => phones.rename(id, name);

  @override
  Future<void> removePhone(String id) async {
    await phones.forget(id);
    await link()?.cutOff(id);
    await settings.forgetSeen(id);
    await host.log('phone_removed');
  }

  @override
  Future<bool> setOutside(String? link) async {
    final server = link == null ? null : OutsideServer.parse(link);
    if (link != null && server == null) return false;
    await phones.setServer(server);
    return true;
  }

  /// Answers one paired phone until it hangs up or goes silent. A code that it
  /// asked for ends with the call, unless its phone was accepted.
  Future<void> serve(SecureLink line) async {
    Invitation? invitation;
    final telling = _repeating(_parents).listen(
      (parents) => unawaited(
        line.send({
          'type': 'family',
          'phones': [
            for (final phone in parents)
              {
                'id': phone.id,
                'name': phone.name,
                'listening': phone.connected,
                'seen': ?phone.lastUsed?.millisecondsSinceEpoch,
              },
          ],
          'outside': _outside.name,
          'level': ?link()?.battery['level'],
          'charging': ?link()?.battery['charging'],
        }),
      ),
      onError: (Object error) => host.log('family_error', {'error': '$error'}),
    );
    final patience = _Patience(line);
    try {
      await for (final request in line.messages) {
        patience.renew();
        // It may have been removed since its last request.
        if (!phones.knows(line.peer)) return;
        final Map<String, dynamic> answer;
        try {
          answer = switch (request['type']) {
            'invite' => await () async {
              final (made, words) = await _invite();
              invitation = made;
              unawaited(
                made.scanned.then(
                  (phone) => line.send({
                    'type': 'scanned',
                    'code': made.code,
                    'name': ?phone?.name,
                  }),
                ),
              );
              return {
                'code': words.code,
                'addresses': words.addresses,
                'network': ?words.network?.text,
              };
            }(),
            'accept' => await _accept(invitation).then((_) => const {}),
            'withdraw' => await () async {
              if (invitation case final made?) await link()?.withdraw(made);
              return const <String, dynamic>{};
            }(),
            'rename' => await renamePhone(
              request['id'] as String,
              request['name'] as String,
            ).then((_) => const {}),
            'remove' => await removePhone(
              request['id'] as String,
            ).then((_) => const {}),
            'outside' => {
              'taken': await setOutside(request['link'] as String?),
            },
            _ => const {},
          };
        } catch (error) {
          await host.log('family_error', {'error': '$error'});
          await line.send({'type': 'failed', 'n': request['n']});
          continue;
        }
        await line.send({'type': 'done', 'n': request['n'], ...answer});
      }
    } finally {
      patience.end();
      await telling.cancel();
      if (invitation case final made?) await link()?.withdraw(made);
    }
  }
}

/// Who may listen, on a parent phone, which asks the nursery phone.
///
/// The call is apart from the one that carries the sound, so nothing that
/// happens here can disturb the night.
class ParentFamily with RealWifi implements FamilyDesk {
  ParentFamily({
    required this.host,
    required this.phones,
    required this.settings,
    required this.onLeft,
    this.nurseryAddress,
    this.port = linkPort,
  });

  @override
  final Host host;
  final PairedPhones phones;
  final Settings settings;

  /// The nursery phone was removed from this one, which ends everything.
  final Future<void> Function() onLeft;

  /// Where the nursery phone is on its own network. Null on any other.
  final String? Function()? nurseryAddress;
  final int port;

  bool _watched = false;
  SecureLink? _line;
  Completer<SecureLink> _connected = Completer();
  final _waiting = <int, Completer<Map<String, dynamic>>>{};
  int _asked = 0;
  Completer<String?>? _scanned;
  String? _code;

  @override
  bool get isSample => false;

  @override
  Stream<FamilyNews> watchPhones() {
    late final StreamController<FamilyNews> news;
    void tell(FamilyNews latest) {
      if (!news.isClosed) news.add(latest);
    }

    news = StreamController(
      onListen: () {
        _watched = true;
        unawaited(_keepAsking(tell, news.addError));
      },
      onCancel: () {
        _watched = false;
        unawaited(_line?.close());
        unawaited(news.close());
      },
    );
    return news.stream;
  }

  Future<void> _keepAsking(
    void Function(FamilyNews) tell,
    void Function(Object) fail,
  ) async {
    final KnownPhone nursery;
    final NurseryFinder finder;
    final String name;
    try {
      nursery = phones.others.single;
      name = await host.phoneName();
      finder = NurseryFinder(
        host: host,
        nurseryKey: nursery.key,
        last: nurseryAddress?.call() ?? await settings.nurseryAddress(),
        canCallOutside: () => phones.ticket != null,
      );
      tell(await _alone(nursery, name, NurseryAnswer.waiting));
    } catch (error) {
      return fail(error);
    }
    while (_watched) {
      var refused = false;
      try {
        final own = await phones.key();
        final (place, line) = await callNursery(
          finder.places(),
          (place) async => place == outsidePlace
              ? SecureLink.callOver(
                  await ServerLine.dial(phones.ticket!),
                  key: own,
                  nurseryKey: nursery.key,
                )
              : SecureLink.call(
                  place,
                  key: own,
                  nurseryKey: nursery.key,
                  port: port,
                ),
        );
        if (place != outsidePlace) finder.last = place;
        if (!_watched) return await line.close();
        refused = await _talk(line, nursery, phoneKeyText(own.public), tell);
      } catch (_) {
        // It is not there, or stopped answering. Both look the same here.
      } finally {
        _hungUp();
      }
      if (!_watched) return;
      tell(
        await _alone(
          nursery,
          name,
          refused
              ? NurseryAnswer.notPaired
              // A phone that can call from outside home needs no Wi-Fi.
              : phones.ticket == null && await wifiAddress() == null
              ? NurseryAnswer.noWifi
              : NurseryAnswer.none,
        ),
      );
      await Future<void>.delayed(const Duration(seconds: 2));
    }
  }

  /// What this phone knows without asking.
  Future<FamilyNews> _alone(
    KnownPhone nursery,
    String name,
    NurseryAnswer answer,
  ) async => FamilyNews([
    FamilyPhone(
      id: 'this',
      name: name,
      role: PhoneRole.parent,
      isThisPhone: true,
    ),
    FamilyPhone(
      id: nursery.key,
      name: nursery.name,
      role: PhoneRole.nursery,
      lastUsed: await settings.seenAt(nursery.key),
    ),
  ], answer);

  /// Returns true when the nursery phone does not know this one any more.
  Future<bool> _talk(
    SecureLink line,
    KnownPhone nursery,
    String own,
    void Function(FamilyNews) tell,
  ) async {
    final alive = Timer.periodic(
      _tellEvery,
      (_) => unawaited(line.send({'type': 'here'})),
    );
    final patience = _Patience(line);
    try {
      unawaited(line.send({'type': 'manage'}));
      await for (final message in line.messages) {
        patience.renew();
        switch (message['type']) {
          case 'refused':
            return true;
          case 'family':
            if (_line == null) {
              _line = line;
              _connected.complete(line);
            }
            tell(_news(message, nursery, own));
          case 'scanned' when message['code'] == _code:
            if (_scanned case final scanned? when !scanned.isCompleted) {
              scanned.complete(message['name'] as String?);
            }
          case 'done':
            _waiting.remove(message['n'])?.complete(message);
          case 'failed':
            _waiting
                .remove(message['n'])
                ?.completeError(StateError('The nursery phone refused'));
        }
      }
      return false;
    } finally {
      alive.cancel();
      patience.end();
      await line.close();
    }
  }

  FamilyNews _news(
    Map<String, dynamic> message,
    KnownPhone nursery,
    String own,
  ) {
    final parents = [
      for (final phone in message['phones'] as List)
        FamilyPhone(
          id: phone['id'] as String,
          name: phone['name'] as String,
          role: PhoneRole.parent,
          isThisPhone: phone['id'] == own,
          connected: phone['listening'] == true,
          lastUsed: switch (phone['seen']) {
            final int at => DateTime.fromMillisecondsSinceEpoch(at),
            _ => null,
          },
        ),
    ];
    return FamilyNews(
      [
        ...parents.where((phone) => phone.isThisPhone),
        ...parents.where((phone) => !phone.isThisPhone),
        FamilyPhone(
          id: nursery.key,
          name: nursery.name,
          role: PhoneRole.nursery,
          connected: true,
          batteryPercent: batteryPercent(message.cast()),
          charging: message['charging'] == true,
        ),
      ],
      NurseryAnswer.given,
      outside: OutsideState.values.asNameMap()[message['outside']],
    );
  }

  void _hungUp() {
    _line = null;
    if (_connected.isCompleted) _connected = Completer();
    final waiting = _waiting.values.toList();
    _waiting.clear();
    for (final answer in waiting) {
      answer.completeError(const SocketException.closed());
    }
    if (_scanned case final scanned? when !scanned.isCompleted) {
      scanned.complete(null);
    }
  }

  Future<Map<String, dynamic>> _ask(
    String type, [
    Map<String, dynamic> about = const {},
  ]) async {
    const patience = Duration(seconds: 10);
    final line = await _connected.future.timeout(patience);
    final n = _asked++;
    final answer = _waiting[n] = Completer();
    unawaited(line.send({'type': type, 'n': n, ...about}));
    return answer.future.timeout(patience);
  }

  @override
  Future<PairingCode> createPairingCode() async {
    final Map<String, dynamic> answer;
    try {
      answer = await _ask('invite');
    } catch (error) {
      throw TroubleException(Trouble.nursery, error);
    }
    _code = answer['code'] as String;
    _scanned = Completer();
    return _codeOf(
      PairingInvitation(
        code: _code!,
        addresses: (answer['addresses'] as List).cast(),
        nurseryKey: phones.others.single.key,
        network: OwnNetwork.parse(answer['network']),
      ),
      DateTime.now().add(_codeLife),
    );
  }

  @override
  Stream<PairedPhone> watchPairing(PairingCode code) =>
      _phoneOf(_scanned!.future, ifWithdrawn: Trouble.nursery);

  @override
  Future<void> acceptPhone() => _ask('accept');

  @override
  Future<void> cancelPairing() async {
    // A call that ended has already withdrawn it.
    if (_line != null) await _ask('withdraw');
  }

  @override
  Future<void> renamePhone(String id, String name) =>
      _ask('rename', {'id': id, 'name': name});

  @override
  Future<bool> setOutside(String? link) async =>
      (await _ask('outside', {'link': link}))['taken'] == true;

  @override
  Future<void> removePhone(String id) async {
    if (id != phones.others.single.key) {
      await _ask('remove', {'id': id});
      return;
    }
    // Leaving. The nursery phone is told if it is there, to keep its list
    // tidy, but it does not have to be: this phone's key is deleted.
    if (_line != null) {
      try {
        final own = phoneKeyText((await phones.key()).public);
        await _ask('remove', {'id': own}).timeout(const Duration(seconds: 2));
      } catch (_) {
        // It hangs up on a phone that it removes, often before the answer.
      }
    }
    _watched = false;
    await phones.forget(id);
    await onLeft();
    await settings.forgetSeen(id);
  }
}

PairingCode _codeOf(PairingInvitation words, DateTime until) => PairingCode(
  payload: words.payload,
  trust: PairingTrust.verified,
  expiresAt: until,
  // Typing can't bring a phone onto the nursery phone's own network.
  typed: words.network == null ? [...words.addresses, words.spacedCode] : [],
);

/// Fails when the code was withdrawn, so that the screen offers a new one.
Stream<PairedPhone> _phoneOf(
  Future<String?> scanned, {
  Trouble ifWithdrawn = Trouble.unknown,
}) => Stream.fromFuture(
  scanned.then(
    (name) => name == null
        ? throw TroubleException(ifWithdrawn, 'The code was withdrawn')
        : PairedPhone(name: name, trust: PairingTrust.verified),
  ),
);
