import 'dart:async';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';

import '../host.dart';
import '../light.dart';
import '../link.dart';
import '../nursery/nursery_status.dart';
import '../outside/door.dart';
import '../pairing/finder.dart';
import '../ui/listening_state.dart';
import 'battery_watch.dart';

/// Runs the nursery phone, and says what the nursery screen may show.
///
/// It lives apart from the screens, because the night goes on without them.
class NurserySession extends ValueNotifier<NurseryStatus> {
  NurserySession({
    required this.host,
    required this.link,
    this.announcer,
    this.door,
    this.reachable = _yes,
    this.ownNetwork = _no,
  }) : super(
         NurseryStatus(
           device: Platform.isIOS
               ? NurseryDevice.iphone
               : NurseryDevice.android,
           soundAt: null,
           parentAt: null,
           microphoneKnown: false,
         ),
       );

  final Host host;
  final NurseryLink link;

  /// Lets the parent phone find this one at a new address.
  final NurseryAnnouncer? announcer;

  /// Lets the parent phones call from outside home.
  final OutsideDoor? door;

  /// Whether this phone is on any network where a parent phone could find it.
  final Future<bool> Function() reachable;
  static Future<bool> _yes() async => true;

  /// Whether the phones do without a Wi-Fi, on the nursery phone's own network.
  final bool Function() ownNetwork;
  static bool _no() => false;
  bool _offline = false;
  final _battery = BatteryWatch();
  int? _lastBeat;
  DateTime? _soundAt;
  bool _stopped = false;

  Future<void> start() async {
    link.addListener(_publish);
    try {
      await _checkAllNight();
      // Capture first: Android refuses a microphone service that starts before
      // the microphone is allowed.
      await link.start();
      announcer?.start();
      door?.start();
      await host.startNursery(camera: link.state.camera != CameraChoice.off);
      _publish();
    } catch (error) {
      await host.log('nursery_start_error', {'error': '$error'});
      await stop();
      rethrow;
    }
  }

  Future<void> stop() async {
    if (_stopped) return;
    _stopped = true;
    link.removeListener(_publish);
    unawaited(announcer?.stop());
    door?.stop();
    try {
      await link.stop();
    } finally {
      await host.stop();
    }
  }

  Future<void> _checkAllNight() async {
    final checks = await host.checks();
    link.allowedAllNight = checks.inOrder(HostCheck.background);
  }

  Future<void> _checkNetwork() async {
    final offline = !await reachable();
    if (offline == _offline || _stopped) return;
    _offline = offline;
    _publish();
  }

  void setLight(NurseryLight? light) {
    final current = link.state.light;
    unawaited(
      link.setLight(
        light == null
            ? current.copyWith(on: false)
            : current.copyWith(
                on: true,
                level: light.brightness,
                flash: light.source == LightSource.flash,
                colour: switch (light.source) {
                  LightSource.redScreen => LightColour.red,
                  LightSource.warmScreen => LightColour.warm,
                  LightSource.whiteScreen => LightColour.white,
                  LightSource.flash => current.colour,
                },
              ),
      ),
    );
  }

  void setCameraSide(CameraSide side) {
    if (side != value.cameraSide) unawaited(link.switchCamera());
  }

  void _publish() {
    final now = clock.now();
    if (link.beats != _lastBeat) {
      _lastBeat = link.beats;
      final db = link.microphoneDb;
      if (db != null && db > -120) _soundAt = now;
      _battery.update(
        now,
        percent: batteryPercent(link.battery),
        charging: link.battery['charging'] as bool?,
      );
      unawaited(_checkAllNight().catchError((_) {}));
      unawaited(_checkNetwork().catchError((_) {}));
    }
    final state = link.state;
    final light = state.light;
    final heard = link.heardAt.values;
    value = NurseryStatus(
      device: value.device,
      soundAt: _soundAt,
      microphoneKnown: link.microphoneDb != null,
      parentAt: heard.isEmpty
          ? null
          : heard.reduce((a, b) => a.isAfter(b) ? a : b),
      phones: heard.where((at) => now.difference(at) <= checkingAfter).length,
      camera: state.camera == CameraChoice.off
          ? NurseryCamera.off
          : link.cameraRunning
          ? NurseryCamera.on
          : NurseryCamera.stopped,
      cameraSide: state.camera == CameraChoice.front
          ? CameraSide.front
          : CameraSide.rear,
      flash: switch (state.flashLevels) {
        0 => FlashSupport.none,
        1 => FlashSupport.onOff,
        _ => FlashSupport.dimmable,
      },
      light: !light.on
          ? null
          : NurseryLight(
              state.usesFlash
                  ? LightSource.flash
                  : switch (light.colour) {
                      LightColour.red => LightSource.redScreen,
                      LightColour.warm => LightSource.warmScreen,
                      LightColour.white => LightSource.whiteScreen,
                    },
              light.level,
            ),
      lightProblem: state.lightProblem,
      cameraStuck: state.cameraStuck,
      offline: _offline,
      ownNetwork: ownNetwork(),
      unplugged: switch ((_battery.since, _battery.percent)) {
        (final since?, final percent?) => Unplugged(
          since: since,
          batteryPercent: percent,
          timeLeft: _battery.timeLeft(now),
        ),
        _ => null,
      },
    );
  }
}
