import 'dart:async';

import 'model.dart';
import 'services.dart';

/// Made-up answers for building and reviewing the screens.
///
/// NOT A PAIRING. No key is made, exchanged or checked, and no alarm sounds.
class SampleSetupServices implements SetupServices, FamilyDesk {
  SampleSetupServices({
    this.checks = eveningChecks,
    DateTime Function()? now,
    this.scannedAfter,
  }) : _now = now ?? DateTime.now;

  static const codePayload = 'SAMPLE ONLY, NOT A PAIRING CODE';

  static const eveningChecks = [
    NightCheck.problem(
      CheckKind.charger,
      CheckProblem.unplugged,
      batteryPercent: 61,
    ),
    NightCheck.ok(CheckKind.microphone),
    NightCheck.ok(CheckKind.camera),
    NightCheck.ok(CheckKind.connection),
    NightCheck.ok(CheckKind.staysOpen),
    NightCheck.ok(CheckKind.alarm),
  ];

  final List<NightCheck> checks;

  /// When the sample code pretends to be scanned. Null means never.
  final Duration? scannedAfter;
  final DateTime Function() _now;

  final _granted = <PhonePermission>{};
  int _louder = 0;

  late final List<FamilyPhone> _phones = [
    const FamilyPhone(
      id: 'sam',
      name: 'Sam’s phone',
      role: PhoneRole.parent,
      isThisPhone: true,
      connected: true,
    ),
    FamilyPhone(
      id: 'alex',
      name: 'Alex’s phone',
      role: PhoneRole.parent,
      connected: true,
      lastUsed: _now(),
    ),
    FamilyPhone(
      id: 'kitchen',
      name: 'Kitchen tablet',
      role: PhoneRole.parent,
      lastUsed: _now().subtract(const Duration(days: 3)),
    ),
    const FamilyPhone(
      id: 'nursery',
      name: 'Old iPhone',
      role: PhoneRole.nursery,
      connected: true,
      batteryPercent: 82,
      charging: true,
    ),
  ];
  final _phoneChanges = StreamController<void>.broadcast();

  @override
  bool get isSample => true;

  @override
  Future<List<PermissionNeed>> permissions(PhoneRole role) async => [
    for (final (permission, required) in switch (role) {
      PhoneRole.nursery => const [
        (PhonePermission.microphone, true),
        (PhonePermission.camera, false),
        (PhonePermission.background, true),
      ],
      PhoneRole.parent => const [
        (PhonePermission.notifications, true),
        (PhonePermission.alarms, true),
      ],
    })
      PermissionNeed(
        permission,
        _granted.contains(permission)
            ? PermissionAnswer.granted
            : PermissionAnswer.notAsked,
        required: required,
      ),
  ];

  @override
  Future<void> requestPermission(
    PhonePermission permission, {
    bool refused = false,
  }) async => _granted.add(permission);

  @override
  Future<String?> wifiAddress() async => 'sample';

  @override
  Future<void> Function()? get openWifi => () async {};

  @override
  OwnNetworkDesk? get ownNetwork => null;

  @override
  String? networkIn(String scanned) => null;

  @override
  Future<PairingCode> createPairingCode() async => PairingCode(
    payload: codePayload,
    expiresAt: _now().add(const Duration(minutes: 10)),
    trust: PairingTrust.sample,
  );

  @override
  Stream<PairedPhone> watchPairing(PairingCode code) => switch (scannedAfter) {
    null => const Stream.empty(),
    final delay => Stream.fromFuture(
      Future.delayed(
        delay,
        () =>
            const PairedPhone(name: 'Sam’s phone', trust: PairingTrust.sample),
      ),
    ),
  };

  @override
  Future<ScanOutcome> redeemCode(String scanned) async => scanned == codePayload
      ? const ScanPaired(
          PairedPhone(name: 'Nursery', trust: PairingTrust.sample),
        )
      : const ScanRejected(ScanRejection.notOurs);

  @override
  Future<void> cancelPairing() async {}

  @override
  Null get redeemTyped => null;

  @override
  Stream<List<NightCheck>> watchChecks() => Stream.value(checks);

  @override
  Future<void> fix(CheckProblem problem) async {}

  @override
  Future<void> startTestAlarm() async {}

  @override
  Future<void> stopTestAlarm() async {}

  @override
  Future<bool> raiseAlarmVolume() async => ++_louder <= 2;

  @override
  Future<void> acceptPhone() async {}

  FamilyNews get _news =>
      FamilyNews(List.of(_phones), NurseryAnswer.given, outside: _outside);
  OutsideState _outside = OutsideState.off;

  @override
  Future<bool> setOutside(String? link) async {
    if (link != null && !link.contains('#')) return false;
    _outside = link == null ? OutsideState.off : OutsideState.ready;
    _phoneChanges.add(null);
    return true;
  }

  @override
  Stream<FamilyNews> watchPhones() async* {
    yield _news;
    await for (final _ in _phoneChanges.stream) {
      yield _news;
    }
  }

  @override
  Future<void> renamePhone(String id, String name) async {
    final i = _phones.indexWhere((phone) => phone.id == id);
    _phones[i] = _phones[i].renamed(name);
    _phoneChanges.add(null);
  }

  @override
  Future<void> removePhone(String id) async {
    _phones.removeWhere((phone) => phone.id == id);
    _phoneChanges.add(null);
  }
}
