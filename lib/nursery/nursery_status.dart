import '../light.dart' show LightProblem;
import '../ui/listening_state.dart';

/// What kind of phone sits in the nursery. It decides what the person setting
/// it up has to know before leaving the room.
enum NurseryDevice {
  /// Stops its camera as soon as the app is not in front, so it stays open.
  iphone,

  /// Keeps running from a service with the screen off.
  android,
}

enum NurseryCamera {
  on,

  /// Never asked for: this is a sound-only night.
  off,

  /// Was on, and the system took it away.
  stopped,
}

/// Which of the phone's cameras looks at the baby.
enum CameraSide {
  rear,
  front;

  CameraSide get other => this == rear ? front : rear;
}

/// The one thing the nursery phone has to say about the night.
enum NurseryHealth {
  /// The microphone is heard and the parent phone is answering, right now.
  listening,

  /// Something has been silent for a few seconds. Not yet a failure.
  checking,

  /// The parent phone does not answer.
  noContact,

  /// This phone hears nothing at all, not even a quiet room.
  microphoneStopped,
}

/// What this phone's flash can do as a lamp.
enum FlashSupport { none, onOff, dimmable }

enum LightSource {
  /// The whole screen, in the colour least likely to wake a baby.
  redScreen,

  /// The whole screen, in a soft orange.
  warmScreen,

  /// The whole screen, for a clearer picture from the front camera.
  whiteScreen,

  /// On the back of the phone. With the front camera it lights the wall behind,
  /// which is softer.
  flash;

  bool get isScreen => this != flash;
}

/// A light in the room. There is none until someone asks for it.
class NurseryLight {
  const NurseryLight(this.source, this.brightness);

  /// Starts low. Turning it up is easier than settling a baby again.
  const NurseryLight.gentle(this.source)
    : brightness = source == LightSource.flash ? .1 : .5;

  final LightSource source;

  /// From 0, the dimmest this phone can do, to 1. Means nothing for a flash that is only on or off.
  final double brightness;
}

/// A charger that was pulled, and what the battery can still do.
class Unplugged {
  const Unplugged({
    required this.since,
    required this.batteryPercent,
    this.timeLeft,
  });

  final DateTime since;
  final int batteryPercent;

  /// Null until the phone has run on battery long enough to estimate.
  final Duration? timeLeft;
}

/// Everything the nursery screens show, with no link to how it is measured.
///
/// Sound and contact are times, not flags. If whatever feeds this stops
/// feeding it, the times grow old and the screen stops saying "Listening" by
/// itself.
class NurseryStatus {
  const NurseryStatus({
    required this.device,
    required this.soundAt,
    required this.parentAt,
    this.phones = 1,
    this.camera = NurseryCamera.on,
    this.cameraSide = CameraSide.rear,
    this.unplugged,
    this.light,
    this.flash = FlashSupport.none,
    this.microphoneKnown = true,
    this.lightProblem,
    this.cameraStuck = false,
    this.offline = false,
    this.ownNetwork = false,
  });

  /// Older than this and it is lost. The parent phone rings at the same time.
  static const lostAfter = Duration(seconds: 45);

  final NurseryDevice device;

  /// When the microphone last delivered plausible sound. Null if it never has.
  final DateTime? soundAt;

  /// When a parent phone last answered. Null if none ever has.
  final DateTime? parentAt;

  /// How many parent phones hear this room. Only counts while one does.
  final int phones;

  /// Whether this phone can tell what its microphone hears. The sound can only
  /// be measured on its way to a parent phone, so with none it is not known.
  final bool microphoneKnown;

  final NurseryCamera camera;
  final CameraSide cameraSide;

  /// Null while the charger is connected.
  final Unplugged? unplugged;

  /// Null while the light is off.
  final NurseryLight? light;
  final FlashSupport flash;

  /// Why the light went off by itself, or did not change.
  final LightProblem? lightProblem;

  /// The last switch to the other camera failed.
  final bool cameraStuck;

  /// This phone is on no network where a parent phone could find it.
  final bool offline;

  /// This phone makes its own network, because there is no Wi-Fi to use.
  final bool ownNetwork;

  bool get screenIsLight => light?.source.isScreen ?? false;

  bool get keepScreenOn => device == NurseryDevice.iphone || screenIsLight;

  /// The flash works with any camera, or none. The screen faces the baby only
  /// when the front camera does.
  List<LightSource> get lightSources => [
    if (camera != NurseryCamera.off && cameraSide == CameraSide.front) ...[
      LightSource.redScreen,
      LightSource.warmScreen,
      LightSource.whiteScreen,
    ],
    if (flash != FlashSupport.none) LightSource.flash,
  ];

  bool get canDim =>
      screenIsLight || (light != null && flash == FlashSupport.dimmable);

  NurseryHealth healthAt(DateTime now) {
    final sound = _state(soundAt, now);
    final parent = _state(parentAt, now);
    // A lost link must not be blamed on the microphone.
    if (parent == ListeningState.notListening && !microphoneKnown) {
      return NurseryHealth.noContact;
    }
    if (sound == ListeningState.notListening) {
      return NurseryHealth.microphoneStopped;
    }
    if (parent == ListeningState.notListening) return NurseryHealth.noContact;
    if (sound == ListeningState.checking || parent == ListeningState.checking) {
      return NurseryHealth.checking;
    }
    return NurseryHealth.listening;
  }

  /// A time in the future means the clock was changed. That proves nothing
  /// about now, so its distance counts as age too.
  static ListeningState _state(DateTime? at, DateTime now) => listeningState(
    sinceContact: at == null ? null : now.difference(at).abs(),
    alarmAfter: lostAfter,
  );

  /// The screen goes dark with the front camera. The flash stays as it is.
  NurseryStatus withCameraSide(CameraSide side) =>
      copyWith(cameraSide: side, light: () => screenIsLight ? null : light);

  NurseryStatus copyWith({
    DateTime? soundAt,
    DateTime? parentAt,
    int? phones,
    NurseryCamera? camera,
    CameraSide? cameraSide,
    Unplugged? Function()? unplugged,
    NurseryLight? Function()? light,
    FlashSupport? flash,
    bool? offline,
    bool? ownNetwork,
  }) => NurseryStatus(
    device: device,
    soundAt: soundAt ?? this.soundAt,
    parentAt: parentAt ?? this.parentAt,
    phones: phones ?? this.phones,
    camera: camera ?? this.camera,
    cameraSide: cameraSide ?? this.cameraSide,
    unplugged: unplugged == null ? this.unplugged : unplugged(),
    light: light == null ? this.light : light(),
    flash: flash ?? this.flash,
    microphoneKnown: microphoneKnown,
    lightProblem: lightProblem,
    cameraStuck: cameraStuck,
    offline: offline ?? this.offline,
    ownNetwork: ownNetwork ?? this.ownNetwork,
  );
}
