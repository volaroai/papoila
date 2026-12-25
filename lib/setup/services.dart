import '../host.dart';
import '../pairing/finder.dart';
import 'model.dart';

/// The Wi-Fi of this phone, which everything between the two phones needs.
abstract interface class WifiDesk {
  /// Where other phones find this one, and different on every network. Null
  /// when this phone is on no Wi-Fi and has no hotspot.
  Future<String?> wifiAddress();

  /// Opens the system's Wi-Fi settings. Null where an app may not.
  Future<void> Function()? get openWifi;

  /// Null on a phone that can't do without a Wi-Fi.
  OwnNetworkDesk? get ownNetwork;
}

/// The nursery phone's own small network, for a place without Wi-Fi. What can
/// go wrong is a `TroubleException`.
abstract interface class OwnNetworkDesk {
  /// Whether this phone makes it, or is on it, now.
  bool get inUse;

  /// What the system will ask before [make]. Null when nothing.
  Future<NetworkQuestion?> question();

  /// Makes it, on the nursery phone.
  Future<void> make();

  /// Whether this parent phone knows it already, so that no scan is needed.
  bool get canJoin;

  /// What the system calls it when it asks. Null while it isn't known.
  String? get name;

  /// Joins it, on a parent phone. The system may ask the person first.
  Future<void> join();
}

mixin RealWifi implements WifiDesk {
  Host get host;

  @override
  Future<String?> wifiAddress() async {
    final addresses = await localAddresses();
    return addresses.isEmpty ? null : addresses.join(',');
  }

  @override
  Future<void> Function()? get openWifi =>
      host.canOpenWifi ? host.openWifi : null;

  @override
  OwnNetworkDesk? get ownNetwork => null;
}

/// Shows a code, and lets in whoever scans it.
abstract interface class CodeDesk implements WifiDesk {
  /// True while nothing behind the screens is real. Every screen says so.
  bool get isSample;

  /// A code that lets one other phone in. The way it works is in
  /// `docs/pairing.md`.
  Future<PairingCode> createPairingCode();

  /// Emits the phone that scanned [code].
  Stream<PairedPhone> watchPairing(PairingCode code);

  /// Remembers the phone that scanned the code. Until then it may only listen
  /// for as long as the code is on screen.
  Future<void> acceptPhone();

  /// Withdraws the code, because its screen was left without going on.
  Future<void> cancelPairing();
}

/// Who may listen. The nursery phone keeps the list, and every phone on it may
/// change it from wherever it is in the home.
abstract interface class FamilyDesk implements CodeDesk {
  /// Emits as things change, for as long as somebody watches. Everything else
  /// here works only during that time.
  Stream<FamilyNews> watchPhones();

  Future<void> renamePhone(String id, String name);

  /// Completes only once the phone really has no access any more.
  Future<void> removePhone(String id);

  /// Lets the paired phones listen from outside home, through the server of
  /// this setup link. Null ends that. Returns false for any other text.
  Future<bool> setOutside(String? link);
}

/// Everything setup needs from the phone and from the other phones.
///
/// `RealSetupServices` works with real phones. `SampleSetupServices` makes
/// everything up, for previews.
abstract class SetupServices implements CodeDesk {
  /// What [role] needs on this phone and platform, in the order to ask.
  Future<List<PermissionNeed>> permissions(PhoneRole role);

  /// Asks, or opens the system settings if the answer was already no. [refused]
  /// says that the code scanner asked and was told no.
  Future<void> requestPermission(
    PhonePermission permission, {
    bool refused = false,
  });

  /// The network that this code asks the phone to join, by its name. Null for
  /// most codes. The system then asks the person, who should know beforehand.
  String? networkIn(String scanned);

  /// Called with whatever text the camera read, so it can be anything.
  Future<ScanOutcome> redeemCode(String scanned);

  /// The same for someone who could not scan. Null when typing isn't offered.
  Future<ScanOutcome> Function(String address, String code)? get redeemTyped;

  /// Emits as things change, for as long as the check is on screen.
  Stream<List<NightCheck>> watchChecks();

  /// Opens the setting that fixes a problem with [CheckProblem.fixedHere].
  Future<void> fix(CheckProblem problem);

  /// Completes once the alarm is really sounding, and throws if it is not.
  Future<void> startTestAlarm();
  Future<void> stopTestAlarm();

  /// Returns false when the alarm is already as loud as it goes.
  Future<bool> raiseAlarmVolume();
}
