import 'dart:async';
import 'dart:io';

import '../host.dart';
import '../light.dart';
import '../link.dart';
import '../outside/door.dart';
import '../outside/server_line.dart';
import '../outside/ticket.dart';
import '../pairing/family.dart';
import '../pairing/finder.dart';
import '../pairing/noise.dart';
import '../pairing/paired_phones.dart';
import '../pairing/pairing_code.dart';
import '../pairing/secure_link.dart';
import '../report.dart';
import '../setup/model.dart';
import '../setup/services.dart';
import '../trouble.dart';
import 'nursery_session.dart';
import 'own_network_keeper.dart';
import 'parent_session.dart';
import 'settings.dart';

/// Setup against the real phone and the real link.
///
/// It holds the night's session from the moment two phones first talk, so that
/// going from setup to monitoring never drops the connection.
class RealSetupServices with RealWifi implements SetupServices {
  RealSetupServices({
    required this.host,
    required this.settings,
    required this.phones,
  });

  @override
  final Host host;
  final PairedPhones phones;
  final Settings settings;

  NurserySession? nursery;
  ParentSession? parent;

  /// The night has begun. Leaving a setup screen no longer ends the session.
  bool started = false;

  late final keeper = OwnNetworkKeeper(
    host: host,
    phones: phones,
    settings: settings,
  );

  @override
  OwnNetworkDesk? get ownNetwork => host.canMakeNetwork ? keeper : null;

  late final _nurseryFamily = NurseryFamily(
    host: host,
    phones: phones,
    settings: settings,
    link: () => nursery?.link,
    door: () => nursery?.door,
    network: () => keeper.current,
  );

  @override
  bool get isSample => false;

  /// Ends whatever this phone was doing.
  Future<void> release() async {
    await _hangUp();
    await keeper.leave();
  }

  /// The same, but stays on the private network, if there is one.
  Future<void> _hangUp() async {
    final running = [nursery?.stop(), parent?.end()].nonNulls.toList();
    nursery = null;
    parent = null;
    started = false;
    await Future.wait(running);
  }

  @override
  Future<List<PermissionNeed>> permissions(PhoneRole role) async {
    final checks = await host.checks();
    // Asking again always leads somewhere: to the question, or to the setting.
    PermissionNeed system(
      PhonePermission permission,
      HostCheck check, {
      bool required = true,
    }) => PermissionNeed(
      permission,
      checks.inOrder(check)
          ? PermissionAnswer.granted
          : PermissionAnswer.notAsked,
      required: required,
    );
    Future<PermissionNeed> capture(
      PhonePermission permission,
      Capture capture, {
      bool required = true,
    }) async =>
        PermissionNeed(permission, switch (await host.captureAnswer(capture)) {
          CaptureAnswer.granted => PermissionAnswer.granted,
          CaptureAnswer.notAsked => PermissionAnswer.notAsked,
          CaptureAnswer.refused => PermissionAnswer.refused,
        }, required: required);
    return switch (role) {
      PhoneRole.nursery => [
        await capture(PhonePermission.microphone, Capture.microphone),
        await capture(PhonePermission.camera, Capture.camera, required: false),
        if (Platform.isAndroid)
          system(PhonePermission.background, HostCheck.background),
      ],
      PhoneRole.parent => [
        system(PhonePermission.notifications, HostCheck.notifications),
        system(PhonePermission.alarms, HostCheck.alarms),
        if (Platform.isAndroid)
          system(
            PhonePermission.background,
            HostCheck.background,
            required: false,
          ),
      ],
    };
  }

  @override
  Future<void> requestPermission(
    PhonePermission permission, {
    bool refused = false,
  }) => switch (permission) {
    PhonePermission.microphone => host.askToCapture(
      Capture.microphone,
      refused: refused,
    ),
    PhonePermission.camera => host.askToCapture(
      Capture.camera,
      refused: refused,
    ),
    PhonePermission.notifications => _fix(HostCheck.notifications),
    PhonePermission.alarms => _fix(HostCheck.alarms),
    PhonePermission.background => _fix(HostCheck.background),
  };

  /// Whether the other phone can be reached at all: over a Wi-Fi, through the
  /// family's server, or on the nursery phone's own network.
  Future<bool> _reachable({required bool outside}) async =>
      outside || keeper.inUse || await wifiAddress() != null;

  Future<void> _fix(HostCheck check) async {
    final failing = (await host.checks()).failing(check).firstOrNull;
    if (failing != null) await host.fixCheck(failing);
  }

  /// Starts listening in the nursery, for the phones that are paired.
  Future<NurserySession> startNursery() async {
    await _hangUp();
    await _makeNetworkAgain();
    // Said at once, because nobody could hear this phone.
    if (!await _reachable(outside: phones.server != null)) {
      throw const TroubleException(Trouble.noWifi);
    }
    final canFilm =
        await host.captureAnswer(Capture.camera) == CaptureAnswer.granted;
    final key = await phones.key();
    final names = await FamilyNames.of(key);
    final link = NurseryLink(
      host: host,
      key: key,
      knows: phones.knows,
      camera: canFilm ? await settings.camera() : CameraChoice.off,
      boost: await settings.nightBoost(),
      onCameraSwitched: settings.saveCamera,
      onNightBoost: settings.saveNightBoost,
      onHeardBy: (key, at) => unawaited(_heardBy(key, at)),
      network: host.canMakeNetwork ? phones.ownNetwork : null,
      onManage: _nurseryFamily.serve,
      ticketFor: (phone) => switch (phones.server) {
        final server? => names.ticket(server, phone),
        null => null,
      },
    );
    final session = NurserySession(
      host: host,
      link: link,
      door: OutsideDoor(host: host, phones: phones, names: names, link: link),
      announcer: NurseryAnnouncer(
        host: host,
        nurseryKey: phoneKeyText(key.public),
      ),
      reachable: () => _reachable(outside: phones.server != null),
      ownNetwork: () => keeper.inUse,
    );
    nursery = session;
    await session.start();
    return session;
  }

  /// On the second night without a Wi-Fi, nobody has to ask for it again.
  Future<void> _makeNetworkAgain() async {
    if (keeper.inUse || !host.canMakeNetwork) return;
    if (!await settings.withoutWifi()) return;
    try {
      await keeper.make(mayAsk: false);
    } catch (error) {
      await host.log('own_network_error', {'error': '$error'});
      // Something else may lead to this phone. If not, the caller says so.
      if (await wifiAddress() == null && phones.server == null) rethrow;
    }
  }

  Future<void> _heardBy(String key, String? at) async {
    _saw(key);
    if (at == null) return;
    await keeper.reached(overOwn: (await ownNetworkAddresses()).contains(at));
  }

  void _saw(String key) => unawaited(settings.saveSeenAt(key, DateTime.now()));

  @override
  Future<PairingCode> createPairingCode() async {
    try {
      // A new phone can only be paired at home, server or not.
      if (await wifiAddress() == null) {
        throw const TroubleException(Trouble.noWifi);
      }
      // A code that ran out is replaced without disturbing the session.
      if (nursery == null) await startNursery();
      return await _nurseryFamily.createPairingCode();
    } catch (error) {
      await host.log('code_error', {'error': '$error'});
      if (!started) await release();
      rethrow;
    }
  }

  @override
  Stream<PairedPhone> watchPairing(PairingCode code) =>
      _nurseryFamily.watchPairing(code);

  /// The person at the nursery phone saw who scanned the code, and went on.
  /// Until then the new phone is not remembered.
  @override
  Future<void> acceptPhone() => _nurseryFamily.acceptPhone();

  @override
  Future<void> cancelPairing() async {
    if (!started) await release();
  }

  @override
  Future<ScanOutcome> redeemCode(String scanned) async {
    final invitation = PairingInvitation.parse(scanned);
    return invitation == null
        ? const ScanRejected(ScanRejection.notOurs)
        : _pair(invitation);
  }

  @override
  Future<ScanOutcome> Function(String address, String code)? get redeemTyped =>
      (address, code) => _pair(
        PairingInvitation(code: normalizeCode(code), addresses: [address]),
      );

  @override
  String? networkIn(String scanned) => host.canMakeNetwork
      ? PairingInvitation.parse(scanned)?.network?.name
      : null;

  Future<ScanOutcome> _pair(PairingInvitation invitation) async {
    await release();
    if (invitation.network case final network? when host.canMakeNetwork) {
      try {
        await keeper.joinTo(network);
      } on TroubleException catch (error) {
        return ScanRejected(
          error.trouble == Trouble.wifiOff
              ? ScanRejection.wifiOff
              : ScanRejection.notJoined,
        );
      }
      final outcome = await _pairWhereWeAre(invitation);
      if (outcome is! ScanPaired) await keeper.leave();
      return outcome;
    }
    return _pairWhereWeAre(invitation);
  }

  Future<ScanOutcome> _pairWhereWeAre(PairingInvitation invitation) async {
    if (await wifiAddress() == null) {
      return const ScanRejected(ScanRejection.noWifi);
    }
    final String address;
    final KnownPhone phone;
    try {
      final SecureLink link;
      (address, link) = await callNursery(
        Stream.fromIterable({?keeper.nursery, ...invitation.addresses}),
        (address) async => SecureLink.call(
          address,
          key: await phones.key(),
          nurseryKey: invitation.nurseryKey,
          code: invitation.code,
        ),
      );
      try {
        phone = await _introduce(link);
      } finally {
        await link.close();
      }
    } on NoiseException {
      return const ScanRejected(ScanRejection.refused);
    } on StateError {
      // It hung up without an answer, which is how a used or wrong code ends.
      return const ScanRejected(ScanRejection.refused);
    } catch (error) {
      final own = await localAddresses();
      final together = invitation.addresses.any(
        (theirs) => own.any((it) => onSameNetwork(it, theirs)),
      );
      await host.log('pairing_error', {
        'error': '$error',
        'sameNetwork': together,
      });
      return ScanRejected(
        own.isEmpty
            ? ScanRejection.noWifi
            : together
            ? ScanRejection.unreachable
            : ScanRejection.otherNetwork,
      );
    }
    if (!keeper.inUse) {
      await settings.saveNurseryAddress(address);
      await settings.saveWithoutWifi(false);
    }
    await phones.add(PhoneRole.parent, phone, network: invitation.network);
    await connectParent();
    return ScanPaired(
      PairedPhone(name: phone.name, trust: PairingTrust.verified),
    );
  }

  /// Only an answer that arrives proves that the other phone knows the code.
  Future<KnownPhone> _introduce(SecureLink link) async {
    await link.send({'type': 'pair', 'name': await host.phoneName()});
    final answer = await link.messages.first.timeout(
      const Duration(seconds: 10),
    );
    if (answer['type'] != 'paired') throw const NoiseException('Refused');
    return KnownPhone.introduced(key: link.peer, name: answer['name']);
  }

  /// Contacts the nursery, silently and with no alarm armed yet.
  Future<ParentSession> connectParent() async {
    await _hangUp();
    final phone = phones.others.single;
    final finder = NurseryFinder(
      host: host,
      nurseryKey: phone.key,
      last: keeper.nursery ?? await settings.nurseryAddress(),
      canCallOutside: () => phones.ticket != null,
    );
    final session = ParentSession(
      host: host,
      link: ParentLink(
        host: host,
        key: await phones.key(),
        nurseryKey: phone.key,
        places: finder.places,
        onReached: (place) {
          _saw(phone.key);
          if (place == outsidePlace) return;
          final overOwn = keeper.isOwn(place);
          unawaited(keeper.reached(overOwn: overOwn));
          if (place == finder.last) return;
          finder.last = place;
          if (!overOwn) unawaited(settings.saveNurseryAddress(place));
        },
        onNetwork: (network) => unawaited(phones.setNetwork(network)),
        outside: () => ServerLine.dial(phones.ticket!),
        onTicket: (ticket) => unawaited(phones.setTicket(ticket)),
      )..spotCrying = await settings.spotCrying(),
      onSpotCrying: settings.saveSpotCrying,
      reachable: () => _reachable(outside: phones.ticket != null),
      ownNetwork: () => keeper.inUse,
    );
    parent = session;
    keeper.onJoined = () => finder.last = keeper.nursery ?? finder.last;
    await session.connect();
    unawaited(_joinAgain(session));
    return session;
  }

  /// On the second night without a Wi-Fi, nobody has to ask for it again. If
  /// this phone is on some Wi-Fi, that may be home, which gets a chance first.
  Future<void> _joinAgain(ParentSession session) async {
    try {
      if (keeper.inUse || !keeper.canJoin) return;
      if (!await settings.withoutWifi()) return;
      if (await wifiAddress() != null) {
        await Future<void>.delayed(const Duration(seconds: 8));
      }
      if (parent != session || session.inContact || keeper.inUse) return;
      await keeper.join();
    } catch (error) {
      // The check on screen shows that there is no contact, and what to do.
      await host.log('own_network_error', {'error': '$error'});
    }
  }

  @override
  Stream<List<NightCheck>> watchChecks() async* {
    final session = parent;
    // Long enough for a phone that is there to answer.
    final patience = DateTime.now().add(const Duration(seconds: 12));
    while (session != null && parent == session) {
      yield nightChecks(
        phone: await host.checks(),
        beat: session.link.nursery,
        problem: session.link.problem,
        inContact: session.inContact,
        reachable: await _reachable(outside: phones.ticket != null),
        waiting: DateTime.now().isBefore(patience),
      );
      await Future<void>.delayed(const Duration(seconds: 1));
    }
  }

  @override
  Future<void> fix(CheckProblem problem) => switch (problem) {
    CheckProblem.alarmTooQuiet => _fix(HostCheck.volume),
    CheckProblem.doNotDisturb => _fix(HostCheck.disturb),
    CheckProblem.noWifi => host.openWifi(),
    _ => _fixAlarm(),
  };

  Future<void> _fixAlarm() async {
    final notifications = (await host.checks()).inOrder(
      HostCheck.notifications,
    );
    await _fix(notifications ? HostCheck.alarms : HostCheck.notifications);
  }

  /// Goes the whole way: the system sets the alarm off, as it would at night.
  @override
  Future<void> startTestAlarm() async {
    final log = File(await host.logPath());
    final before = await log.length();
    await host.testAlarm();
    // The alarm rings from its own process, which can only leave word in the
    // log. An iPhone app sees that the system alarm went off, and no more.
    final sounding = Platform.isAndroid ? 'ringing' : 'deadman_fired';
    final deadline = DateTime.now().add(const Duration(seconds: 15));
    while (DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 300));
      final bytes = await log.openRead(before).expand((it) => it).toList();
      final news = LogEntry.parse(String.fromCharCodes(bytes));
      if (news.any((entry) => entry.event == sounding)) return;
    }
    throw TimeoutException('The test alarm never rang');
  }

  @override
  Future<void> stopTestAlarm() => host.acknowledge();

  @override
  Future<bool> raiseAlarmVolume() => host.raiseAlarmVolume();

  /// Who may listen. On the nursery phone that is its own list, and on a
  /// parent phone the nursery phone is asked.
  FamilyDesk family(
    PhoneRole role, {
    required Future<void> Function() onLeft,
  }) => switch (role) {
    PhoneRole.nursery => _nurseryFamily,
    PhoneRole.parent => ParentFamily(
      host: host,
      phones: phones,
      settings: settings,
      onLeft: onLeft,
      nurseryAddress: () => keeper.nursery,
    ),
  };
}

/// Tonight's check, from what both phones report. A nursery check is left out,
/// and so stays pending, while there is no contact to answer it.
List<NightCheck> nightChecks({
  required Map<String, bool> phone,
  required Map<String, dynamic> beat,
  required String? problem,
  required bool inContact,
  required bool reachable,
  required bool waiting,
}) {
  final alarm =
      !phone.inOrder(HostCheck.notifications) ||
          !phone.inOrder(HostCheck.alarms)
      ? CheckProblem.alarmNotAllowed
      : !phone.inOrder(HostCheck.volume)
      ? CheckProblem.alarmTooQuiet
      : !phone.inOrder(HostCheck.disturb)
      ? CheckProblem.doNotDisturb
      : null;
  NightCheck check(CheckKind kind, CheckProblem? problem, {int? battery}) =>
      problem == null
      ? NightCheck.ok(kind)
      : NightCheck.problem(kind, problem, batteryPercent: battery);

  final db = beat['db'] as num?;
  return [
    check(CheckKind.alarm, alarm),
    if (inContact) ...[
      check(CheckKind.connection, null),
      check(
        CheckKind.charger,
        beat['charging'] == true ? null : CheckProblem.unplugged,
        battery: batteryPercent(beat),
      ),
      if (db != null || problem == 'microphone_silent')
        check(
          CheckKind.microphone,
          db != null && db > -120 ? null : CheckProblem.microphoneSilent,
        ),
      check(
        CheckKind.camera,
        beat['cameraRunning'] == true ? null : CheckProblem.cameraOff,
      ),
      check(
        CheckKind.staysOpen,
        beat['allNight'] == true ? null : CheckProblem.mayClose,
      ),
    ] else if (!reachable)
      check(CheckKind.connection, CheckProblem.noWifi)
    else if (problem == 'microphone_silent')
      check(CheckKind.microphone, CheckProblem.microphoneSilent)
    // The nursery phone answered, so there is nothing to wait for.
    else if (problem == 'not_paired')
      check(CheckKind.connection, CheckProblem.notPaired)
    else if (problem == 'busy')
      check(CheckKind.connection, CheckProblem.otherListening)
    else if (!waiting)
      check(CheckKind.connection, CheckProblem.noContact),
  ];
}
