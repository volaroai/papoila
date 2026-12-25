import 'package:flutter/foundation.dart';

import '../crying.dart';
import '../light.dart';
import '../ui/listening_state.dart';

enum Network {
  homeWifi,
  internet,

  /// Phone to phone on a local network, which may not be the home one.
  direct,
}

/// Extras that need something at the other end. The screens leave out every
/// one that does not work yet, so no button ever does nothing.
enum ParentAbility {
  talk,
  whiteNoise,
  nightLight,
  nightBoost,
  switchCamera,
  hush,
}

/// Everything the parent phone knows about the night at one moment.
///
/// It holds what was measured, never a conclusion: [state] works out whether
/// the nursery is being heard from [sinceContact] alone.
@immutable
class ParentStatus {
  const ParentStatus({
    required this.at,
    required this.sinceContact,
    this.alarmAfter = const Duration(seconds: 45),
    this.level = 0,
    this.loudSince,
    this.cryingSince,
    this.cryWatch = CryWatch.off,
    this.hushedUntil,
    this.battery,
    this.charging,
    this.unpluggedAt,
    this.batteryLeft,
    this.cameraRunning = true,
    this.cameraWanted = true,
    this.sinceFrame,
    this.network,
    this.weakSignal = false,
    this.alarmReady = false,
    this.alarmTestedAt,
    this.alarmRinging = false,
    this.listeningPhones = 1,
    this.removed = false,
    this.offline = false,
    this.ownNetwork = false,
    this.cameraStuck = false,
    this.whiteNoise = false,
    this.nightLight = false,
    this.nightLightLevel,
    this.nightLightFlash,
    this.lightProblem,
    this.nightBoost = false,
    this.boostTooWarm = false,
    this.abilities = const {},
  });

  /// The moment this describes. Every other time here is measured from it.
  final DateTime at;

  /// How long ago the nursery was last known to be heard. Null means never.
  final Duration? sinceContact;
  final Duration alarmAfter;

  /// How loud the room is, from 0 to 1.
  final double level;

  /// When the current noise began. Null while the room is quiet.
  final DateTime? loudSince;

  /// When it began to sound like crying. A guess, and only ever a label: the
  /// room is loud or quiet whatever this says.
  final DateTime? cryingSince;
  final CryWatch cryWatch;

  /// Loud alerts stay silent until then. Lost contact always sounds.
  final DateTime? hushedUntil;

  /// The nursery phone's battery, in percent.
  final int? battery;
  final bool? charging;
  final DateTime? unpluggedAt;
  final Duration? batteryLeft;

  final bool cameraRunning;

  /// False on a night with sound alone, when no camera is not a problem.
  final bool cameraWanted;

  /// How old the newest picture is. Null before the first one arrives.
  final Duration? sinceFrame;

  final Network? network;
  final bool weakSignal;

  /// Whether this phone is allowed and able to sound the alarm.
  final bool alarmReady;
  final DateTime? alarmTestedAt;
  final bool alarmRinging;

  /// How many parent phones are connected, as the nursery phone counts them.
  final int listeningPhones;

  /// The nursery phone answers, but somebody removed this phone there.
  final bool removed;

  /// This phone is on no network that could lead to the nursery phone.
  final bool offline;

  /// The phones are on the nursery phone's own network, which reaches less far
  /// than a router.
  final bool ownNetwork;

  /// The nursery phone could not change to its other camera.
  final bool cameraStuck;

  final bool whiteNoise;
  final bool nightLight;

  /// From 0, the dimmest, to 1. Null when it can only be on or off.
  final double? nightLightLevel;

  /// Whether the light is the flash rather than the screen. Null when there is
  /// only one of them to choose.
  final bool? nightLightFlash;
  final LightProblem? lightProblem;

  /// The nursery phone brightens its dark picture.
  final bool nightBoost;

  /// It stopped doing so to cool down.
  final bool boostTooWarm;
  final Set<ParentAbility> abilities;

  bool can(ParentAbility ability) => abilities.contains(ability);

  /// When the nursery was last heard. Null means never.
  DateTime? get lastContact =>
      sinceContact == null ? null : at.subtract(sinceContact!);

  ListeningState get state => listeningState(
    sinceContact: sinceContact,
    alarmAfter: alarmAfter,
    loud: loudSince != null,
  );

  /// Anything older than this is a frozen picture, not a live one.
  static const pictureGoesStaleAfter = Duration(seconds: 2);

  bool get pictureIsLive =>
      cameraRunning &&
      sinceFrame != null &&
      sinceFrame! <= pictureGoesStaleAfter;

  /// The same facts, seen [time] later without any news.
  ParentStatus olderBy(Duration time) => copyWith(
    at: at.add(time),
    sinceContact: () => sinceContact == null ? null : sinceContact! + time,
    sinceFrame: () => sinceFrame == null ? null : sinceFrame! + time,
  );

  ParentStatus copyWith({
    DateTime? at,
    ValueGetter<Duration?>? sinceContact,
    double? level,
    ValueGetter<DateTime?>? loudSince,
    ValueGetter<DateTime?>? cryingSince,
    CryWatch? cryWatch,
    ValueGetter<DateTime?>? hushedUntil,
    int? battery,
    bool? charging,
    ValueGetter<DateTime?>? unpluggedAt,
    ValueGetter<Duration?>? batteryLeft,
    bool? cameraRunning,
    ValueGetter<Duration?>? sinceFrame,
    bool? alarmRinging,
    int? listeningPhones,
    bool? removed,
    bool? offline,
    bool? ownNetwork,
    bool? cameraStuck,
    bool? whiteNoise,
    bool? nightLight,
    bool? nightLightFlash,
    bool? nightBoost,
  }) => ParentStatus(
    at: at ?? this.at,
    sinceContact: sinceContact == null ? this.sinceContact : sinceContact(),
    alarmAfter: alarmAfter,
    level: level ?? this.level,
    loudSince: loudSince == null ? this.loudSince : loudSince(),
    cryingSince: cryingSince == null ? this.cryingSince : cryingSince(),
    cryWatch: cryWatch ?? this.cryWatch,
    hushedUntil: hushedUntil == null ? this.hushedUntil : hushedUntil(),
    battery: battery ?? this.battery,
    charging: charging ?? this.charging,
    unpluggedAt: unpluggedAt == null ? this.unpluggedAt : unpluggedAt(),
    batteryLeft: batteryLeft == null ? this.batteryLeft : batteryLeft(),
    cameraRunning: cameraRunning ?? this.cameraRunning,
    cameraWanted: cameraWanted,
    sinceFrame: sinceFrame == null ? this.sinceFrame : sinceFrame(),
    network: network,
    weakSignal: weakSignal,
    alarmReady: alarmReady,
    alarmTestedAt: alarmTestedAt,
    alarmRinging: alarmRinging ?? this.alarmRinging,
    listeningPhones: listeningPhones ?? this.listeningPhones,
    removed: removed ?? this.removed,
    offline: offline ?? this.offline,
    ownNetwork: ownNetwork ?? this.ownNetwork,
    cameraStuck: cameraStuck ?? this.cameraStuck,
    whiteNoise: whiteNoise ?? this.whiteNoise,
    nightLight: nightLight ?? this.nightLight,
    nightLightLevel: nightLightLevel,
    nightLightFlash: nightLightFlash ?? this.nightLightFlash,
    lightProblem: lightProblem,
    nightBoost: nightBoost ?? this.nightBoost,
    boostTooWarm: boostTooWarm,
    abilities: abilities,
  );
}

/// What the parent can do from these screens. The real monitoring implements
/// this; the screens never assume that a request worked, and wait for the next
/// [ParentStatus] to say so.
abstract interface class ParentControls {
  /// Ends the night.
  void stop();

  /// Asks for live video, or stops it to save battery.
  void watch(bool on);

  /// Sends this phone's microphone to the nursery while true.
  void talk(bool on);
  void setWhiteNoise(bool on);
  void setNightLight(bool on);
  void setNightLightLevel(double level);

  /// Lights the room with the flash, or else with the screen.
  void setNightLightFlash(bool flash);
  void switchCamera();

  /// Has the nursery phone say when it sounds like crying.
  void spotCrying(bool on);
  void setNightBoost(bool on);

  /// Keeps loud alerts silent for [time]. Must never silence lost contact.
  void hush(Duration time);

  /// Stops the sound of a ringing alarm. The screen stays yellow.
  void silenceAlarm();
  void reconnect();
}
