import 'nursery_status.dart';

/// Example nights for previews and tests, all relative to one moment.
Map<String, NurseryStatus> nurserySamples(NurseryDevice device, DateTime now) {
  final listening = NurseryStatus(
    device: device,
    soundAt: now,
    parentAt: now,
    flash: FlashSupport.dimmable,
  );
  final unplugged = Unplugged(
    since: now.subtract(const Duration(minutes: 2)),
    batteryPercent: 61,
    timeLeft: const Duration(hours: 2, minutes: 20),
  );
  final lostAt = now.subtract(const Duration(minutes: 1));
  return {
    'listening': listening,
    'red_light': listening.copyWith(
      cameraSide: CameraSide.front,
      light: () => const NurseryLight.gentle(LightSource.redScreen),
    ),
    'white_light': listening.copyWith(
      cameraSide: CameraSide.front,
      light: () => const NurseryLight(LightSource.whiteScreen, .9),
    ),
    'flash': listening.copyWith(
      light: () => const NurseryLight.gentle(LightSource.flash),
    ),
    'checking': listening.copyWith(
      parentAt: now.subtract(const Duration(seconds: 20)),
    ),
    'no_contact': listening.copyWith(parentAt: lostAt),
    'own_network': listening.copyWith(parentAt: lostAt, ownNetwork: true),
    'offline': listening.copyWith(parentAt: lostAt, offline: true),
    'microphone_stopped': listening.copyWith(soundAt: lostAt),
    'unplugged': listening.copyWith(unplugged: () => unplugged),
    'camera_stopped': listening.copyWith(camera: NurseryCamera.stopped),
    'everything_wrong': listening.copyWith(
      parentAt: lostAt,
      camera: NurseryCamera.stopped,
      unplugged: () => unplugged,
      cameraSide: CameraSide.front,
      light: () => const NurseryLight.gentle(LightSource.redScreen),
    ),
  };
}
