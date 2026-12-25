import 'package:material_ui/material_ui.dart';

enum CameraChoice { rear, front, off }

enum LightColour {
  white(Color(0xFFFFFFFF)),
  warm(Color(0xFFFFB46B)),
  red(Color(0xFFFF2000));

  const LightColour(this.color);

  final Color color;
}

/// Why the light went off by itself, or did not change.
enum LightProblem { tooWarm, lowBattery, failed }

/// What lights the room: the flash, whichever camera is filming, or the screen
/// beside the front one.
@immutable
class Light {
  const Light({
    this.on = false,
    this.level = 0.3,
    this.colour = LightColour.white,
    this.flash = false,
  });

  /// A phone with an older version doesn't say [flash], and then means [before].
  Light.fromJson(Map<String, dynamic> json, {Light before = const Light()})
    : on = json['on'] as bool,
      flash = json['flash'] as bool? ?? before.flash,
      level = (json['level'] as num).toDouble().clamp(0.0, 1.0),
      colour = LightColour.values.byName(json['colour'] as String);

  final bool on;

  /// From 0, the dimmest the phone can do, to 1.
  final double level;
  final LightColour colour;

  /// Whether to use the flash where the screen could light the room as well.
  final bool flash;

  Light copyWith({bool? on, double? level, LightColour? colour, bool? flash}) =>
      Light(
        on: on ?? this.on,
        level: level ?? this.level,
        colour: colour ?? this.colour,
        flash: flash ?? this.flash,
      );

  Map<String, dynamic> toJson() => {
    'on': on,
    'level': level,
    'colour': colour.name,
    'flash': flash,
  };
}

/// What the parent phone needs to know to control the nursery phone.
@immutable
class NurseryState {
  const NurseryState({
    this.camera = CameraChoice.off,
    this.light = const Light(),
    this.flashLevels = 0,
    this.lightProblem,
    this.cameraStuck = false,
    this.canBoost = false,
    this.nightBoost = false,
    this.boostTooWarm = false,
  });

  NurseryState.fromJson(Map<String, dynamic> json)
    : camera = CameraChoice.values.byName(json['camera'] as String),
      light = Light.fromJson(json['light'] as Map<String, dynamic>),
      flashLevels = json['flashLevels'] as int,
      canBoost = json['canBoost'] == true,
      nightBoost = json['nightBoost'] == true,
      boostTooWarm = json['boostTooWarm'] == true,
      cameraStuck = json['cameraStuck'] == true,
      lightProblem = LightProblem.values.asNameMap()[json['lightProblem']];

  final CameraChoice camera;
  final Light light;

  /// Brightness steps of the flash: 0 without a flash, 1 when it is only on
  /// or off.
  final int flashLevels;

  /// Why the light went off by itself or did not come on.
  final LightProblem? lightProblem;

  /// The last switch to the other camera failed.
  final bool cameraStuck;

  /// Whether this phone can brighten a dark picture, and whether it does.
  final bool canBoost;
  final bool nightBoost;

  /// The brightening stopped because the phone got too warm.
  final bool boostTooWarm;

  bool get hasFlash => flashLevels > 0;

  /// The screen faces the baby only when the front camera does.
  bool get hasScreenLight => camera == CameraChoice.front;

  bool get hasLight => hasFlash || hasScreenLight;

  /// What the light is, or would be if it were on.
  bool get usesFlash => hasFlash && (light.flash || !hasScreenLight);

  bool get canDim => usesFlash ? flashLevels > 1 : hasScreenLight;

  NurseryState withLight(Light light) => NurseryState(
    camera: camera,
    light: light,
    flashLevels: flashLevels,
    lightProblem: lightProblem,
    cameraStuck: cameraStuck,
    canBoost: canBoost,
    nightBoost: nightBoost,
    boostTooWarm: boostTooWarm,
  );

  Map<String, dynamic> toJson() => {
    'camera': camera.name,
    'light': light.toJson(),
    'flashLevels': flashLevels,
    'lightProblem': lightProblem?.name,
    'cameraStuck': cameraStuck,
    'canBoost': canBoost,
    'nightBoost': nightBoost,
    'boostTooWarm': boostTooWarm,
  };
}

/// Why the light must go off before it costs the night, or null.
///
/// Android gives the battery temperature. Its thermal status and the iPhone's
/// thermal state both reach 2 when the phone starts to slow itself down.
LightProblem? lightDanger(Map<String, dynamic> battery) {
  final celsius = battery['tempC'] as num?;
  final thermal = battery['thermal'] as num?;
  if ((celsius ?? 0) >= 42 || (thermal ?? 0) >= 2) {
    return LightProblem.tooWarm;
  }
  final level = battery['level'] as num;
  if (battery['charging'] != true && level >= 0 && level <= 20) {
    return LightProblem.lowBattery;
  }
  return null;
}
