/// What the setup screens show. Plain values, so real checks, real pairing and
/// sample data all look the same to the screens.
library;

enum PhoneRole { nursery, parent }

/// Whether a pairing can be trusted. The screens word every claim from this.
enum PairingTrust {
  /// Nothing was exchanged. The screens must say so.
  sample,

  /// Both phones hold and have checked each other's public key. How, and what
  /// that does and doesn't protect, is in `docs/pairing.md`.
  verified,
}

class PairingCode {
  const PairingCode({
    required this.payload,
    required this.trust,
    this.expiresAt,
    this.typed = const [],
  });

  /// The text inside the QR code.
  final String payload;

  /// Null for a code that lasts until it is replaced.
  final DateTime? expiresAt;

  /// The same thing in lines a person can type.
  final List<String> typed;
  final PairingTrust trust;
}

class PairedPhone {
  const PairedPhone({required this.name, required this.trust});

  final String name;
  final PairingTrust trust;
}

sealed class ScanOutcome {
  const ScanOutcome();
}

class ScanPaired extends ScanOutcome {
  const ScanPaired(this.phone);

  final PairedPhone phone;
}

class ScanRejected extends ScanOutcome {
  const ScanRejected(this.reason);

  final ScanRejection reason;
}

enum ScanRejection {
  notOurs,
  expired,
  alreadyUsed,

  /// Old, used or mistyped. The nursery phone doesn't tell a stranger which.
  refused,

  /// The code names another network than the one this phone is on.
  otherNetwork,

  /// This phone is on no Wi-Fi.
  noWifi,

  /// Its Wi-Fi is switched off, which the nursery phone's own network needs.
  wifiOff,

  /// It didn't get onto the nursery phone's own network.
  notJoined,
  unreachable,
}

enum PhonePermission {
  microphone,
  camera,
  notifications,
  alarms,

  /// Android only: keep running with the screen off.
  background,
}

enum PermissionAnswer {
  notAsked,
  granted,

  /// The system will not ask again. Only its settings can change this.
  refused,
}

class PermissionNeed {
  const PermissionNeed(this.permission, this.answer, {this.required = true});

  final PhonePermission permission;
  final PermissionAnswer answer;

  /// Without it the phone cannot do its job, so setup does not continue.
  final bool required;

  bool get granted => answer == PermissionAnswer.granted;
}

enum CheckKind { charger, microphone, camera, connection, staysOpen, alarm }

enum CheckProblem {
  // A problem that blocks would leave nobody listening, or nobody woken.
  microphoneOff(blocks: true),
  microphoneSilent(blocks: true),
  noContact(blocks: true),

  /// This phone is on no Wi-Fi, so it can't reach the nursery phone.
  noWifi(blocks: true, fixedHere: true),

  /// The nursery phone answers, but no longer knows this one.
  notPaired(blocks: true),

  /// As many parent phones as there can be are already listening.
  otherListening(blocks: true),
  alarmNotAllowed(blocks: true, fixedHere: true),
  alarmTooQuiet(blocks: true, fixedHere: true),
  doNotDisturb(blocks: true, fixedHere: true),

  /// The check itself gave no answer, which is never good news.
  noAnswer(blocks: true),
  unplugged(blocks: false),
  cameraOff(blocks: false),
  mayClose(blocks: false);

  const CheckProblem({required this.blocks, this.fixedHere = false});

  final bool blocks;

  /// This phone's own settings can fix it. The rest needs the nursery phone.
  final bool fixedHere;
}

class NightCheck {
  const NightCheck.ok(this.kind) : problem = null, batteryPercent = null;

  const NightCheck.problem(
    this.kind,
    CheckProblem this.problem, {
    this.batteryPercent,
  });

  final CheckKind kind;
  final CheckProblem? problem;

  /// Set when [problem] is [CheckProblem.unplugged].
  final int? batteryPercent;
}

/// Tonight's check as a whole. A check with no result yet counts as pending,
/// so a forgotten check can never look like a passed one.
class NightReadiness {
  NightReadiness(Iterable<NightCheck> checks)
    : _byKind = {for (final check in checks) check.kind: check};

  /// Every check failed to answer.
  NightReadiness.noAnswer()
    : this([
        for (final kind in CheckKind.values)
          NightCheck.problem(kind, CheckProblem.noAnswer),
      ]);

  final Map<CheckKind, NightCheck> _byKind;

  NightCheck? operator [](CheckKind kind) => _byKind[kind];

  bool get pending => _byKind.length < CheckKind.values.length;

  /// Worst first.
  List<NightCheck> get problems {
    final found = [
      for (final kind in CheckKind.values)
        if (_byKind[kind] case final check? when check.problem != null) check,
    ];
    return [
      ...found.where((check) => check.problem!.blocks),
      ...found.where((check) => !check.problem!.blocks),
    ];
  }

  bool get canStart =>
      !pending && !problems.any((check) => check.problem!.blocks);
}

/// How much a list of phones can be relied on.
enum NurseryAnswer {
  /// Not yet, but it may still come. Only this phone's own facts are known.
  waiting,

  /// The nursery phone itself says who may listen.
  given,

  /// It is off, elsewhere, or not listening.
  none,

  /// This phone is on no Wi-Fi, so it could not even ask.
  noWifi,

  /// It does not know this phone any more.
  notPaired,
}

/// Whether paired phones can listen from outside home.
enum OutsideState {
  off,

  /// Set up, but the nursery phone is not listening.
  asleep,
  connecting,
  ready,

  /// The server does not take the code in the setup link.
  wrongCode,

  /// No internet, or no server at that address.
  noServer,
}

class FamilyNews {
  const FamilyNews(this.phones, this.answer, {this.outside});

  final List<FamilyPhone> phones;
  final NurseryAnswer answer;

  /// Null while it isn't known.
  final OutsideState? outside;
}

/// A phone that has access to the nursery, or the one inside it.
class FamilyPhone {
  const FamilyPhone({
    required this.id,
    required this.name,
    required this.role,
    this.isThisPhone = false,
    this.connected = false,
    this.lastUsed,
    this.batteryPercent,
    this.charging = false,
  });

  final String id;
  final String name;
  final PhoneRole role;
  final bool isThisPhone;
  final bool connected;
  final DateTime? lastUsed;
  final int? batteryPercent;
  final bool charging;

  FamilyPhone renamed(String name) => FamilyPhone(
    id: id,
    name: name,
    role: role,
    isThisPhone: isThisPhone,
    connected: connected,
    lastUsed: lastUsed,
    batteryPercent: batteryPercent,
    charging: charging,
  );
}
