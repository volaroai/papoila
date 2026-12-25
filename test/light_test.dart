import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:night_test/light.dart';

void main() {
  const cool = {'level': 80, 'charging': true, 'tempC': 34.0, 'thermal': 0};

  test('the light goes off before heat or a flat battery ends the night', () {
    expect(lightDanger(cool), isNull);
    expect(lightDanger({...cool, 'tempC': 42.0}), LightProblem.tooWarm);
    expect(lightDanger({...cool, 'thermal': 2}), LightProblem.tooWarm);
    expect(lightDanger({...cool, 'level': 15}), isNull, reason: 'charging');
    expect(
      lightDanger({...cool, 'level': 15, 'charging': false}),
      LightProblem.lowBattery,
    );
  });

  test('the parent phone receives the state the nursery sent', () {
    const sent = NurseryState(
      camera: CameraChoice.front,
      light: Light(on: true, level: 0.7, colour: LightColour.red, flash: true),
      flashLevels: 1,
      lightProblem: LightProblem.failed,
      canBoost: true,
      nightBoost: true,
      boostTooWarm: true,
    );
    final text = jsonEncode(sent);
    final received = NurseryState.fromJson(
      jsonDecode(text) as Map<String, dynamic>,
    );
    expect(jsonEncode(received), text);
  });

  test('the flash works with any camera, the screen with the front one', () {
    NurseryState state(
      CameraChoice camera, {
      bool flash = false,
      int levels = 1,
    }) => NurseryState(
      camera: camera,
      light: Light(flash: flash),
      flashLevels: levels,
    );
    expect(state(CameraChoice.rear).usesFlash, isTrue);
    expect(state(CameraChoice.off).usesFlash, isTrue);
    expect(state(CameraChoice.front).usesFlash, isFalse);
    expect(state(CameraChoice.front).canDim, isTrue);
    expect(state(CameraChoice.front, flash: true).usesFlash, isTrue);
    expect(state(CameraChoice.front, flash: true).canDim, isFalse);
    final without = state(CameraChoice.front, flash: true, levels: 0);
    expect(without.usesFlash, isFalse, reason: 'it has none');
    expect(state(CameraChoice.rear, levels: 0).hasLight, isFalse);
  });

  test('versions from before understand each other', () {
    final old = NurseryState.fromJson({
      'camera': 'rear',
      'light': {'on': false, 'level': .3, 'colour': 'white'},
      'flashLevels': 1,
      'lightProblem': null,
    });
    expect(old.canBoost, isFalse);
    expect(old.usesFlash, isTrue);
    final asked = Light.fromJson({
      'on': true,
      'level': .3,
      'colour': 'white',
    }, before: const Light(flash: true));
    expect(asked.flash, isTrue, reason: 'an older parent phone cannot choose');
  });
}
