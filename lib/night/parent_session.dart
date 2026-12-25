import 'dart:async';
import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';

import '../crying.dart';
import '../host.dart';
import '../light.dart';
import '../link.dart';
import '../parent/parent_status.dart';
import '../ui/listening_state.dart';
import 'battery_watch.dart';
import 'loudness.dart';

/// Runs the parent phone, and says what the parent screen may show.
///
/// It lives apart from the screens, because the night goes on without them.
/// First it only [connect]s, silently, so tonight's check has real answers.
/// The alarms are armed, and the sound is on, from [begin].
class ParentSession extends ValueNotifier<ParentStatus>
    implements ParentControls {
  ParentSession({
    required this.host,
    required this.link,
    this.onStop,
    this.onSpotCrying,
    this.reachable = _yes,
    this.ownNetwork = _no,
  }) : super(ParentStatus(at: clock.now(), sinceContact: null));

  final Host host;
  final ParentLink link;

  /// The parent held "Stop".
  VoidCallback? onStop;

  /// Told what the parent chose, to remember it.
  final ValueChanged<bool>? onSpotCrying;

  /// Whether this phone is on any network where it could find the nursery.
  final Future<bool> Function() reachable;
  static Future<bool> _yes() async => true;

  /// Whether the phones do without a Wi-Fi, on the nursery phone's own network.
  final bool Function() ownNetwork;
  static bool _no() => false;
  bool _offline = false;

  /// Set once the test alarm was heard.
  DateTime? alarmTestedAt;

  AlarmTimings _timings = AlarmTimings.night;
  final _loudness = LoudnessJudge();
  final _crying = CryJudge();
  final _battery = BatteryWatch();
  DateTime? _lastGood;
  Stopwatch? _sinceGood;
  StreamSubscription<Map<String, dynamic>>? _events;
  Timer? _tick;
  Timer? _frames;
  int? _framesSeen;
  DateTime? _frameAt;
  bool _alarmReady = false;
  bool _rang = false;
  bool _silenced = false;
  bool _stopped = false;

  Future<void> connect() async {
    link
      ..muted = true
      ..addListener(_publish);
    _events = host.events.listen((event) {
      switch (event['e']) {
        case 'app_alarm' || 'deadman_fired':
          _rang = true;
          _silenced = false;
        case 'alarm_silenced':
          _rang = false;
          _silenced = event['cause'] == 'parent';
      }
      _publish();
    });
    _tick = Timer.periodic(beatEvery, (_) {
      _publish();
      unawaited(_refreshAlarm());
      unawaited(_checkNetwork().catchError((_) {}));
    });
    await _refreshAlarm();
    await link.start();
  }

  /// Arms every alarm, then turns the sound on.
  Future<void> begin(
    AlarmTimings timings, {
    bool backupNotification = true,
  }) async {
    _timings = timings;
    await host.startParent(timings, backupNotification: backupNotification);
    link.muted = false;
    _publish();
  }

  Future<void> end() async {
    if (_stopped) return;
    _stopped = true;
    _tick?.cancel();
    _frames?.cancel();
    link.removeListener(_publish);
    unawaited(_events?.cancel());
    try {
      await link.stop();
    } finally {
      await host.stop();
    }
  }

  Future<void> _checkNetwork() async {
    final offline = !await reachable();
    if (offline == _offline) return;
    _offline = offline;
    _publish();
  }

  Future<void> _refreshAlarm() async {
    bool ready;
    try {
      final checks = await host.checks();
      ready = HostCheck.alarmPath.every(checks.inOrder);
    } catch (_) {
      ready = false;
    }
    if (ready == _alarmReady) return;
    _alarmReady = ready;
    _publish();
  }

  /// The stopwatch stands still while the phone sleeps, and the wall clock can
  /// be set back. The longer of the two never flatters the connection.
  Duration? _sinceContact(DateTime now) {
    final lastGood = _lastGood, stopwatch = _sinceGood;
    if (lastGood == null || stopwatch == null) return null;
    return Duration(
      microseconds: math.max(
        stopwatch.elapsedMicroseconds,
        now.difference(lastGood).inMicroseconds,
      ),
    );
  }

  /// Whether the nursery is being heard right now.
  bool get inContact => switch (_sinceContact(clock.now())) {
    final since? => since <= checkingAfter,
    null => false,
  };

  void _publish() {
    if (_stopped) return;
    final now = clock.now();
    final beat = link.nursery;
    final db = (beat['db'] as num?)?.toDouble();
    if (link.lastGood != _lastGood) {
      _lastGood = link.lastGood;
      _sinceGood = clock.stopwatch()..start();
      _silenced = false;
      if (db != null) _loudness.add(now, db);
      if (link.spotCrying) _crying.add(now, beat['crying'] as bool?);
      _battery.update(
        now,
        percent: batteryPercent(beat),
        charging: beat['charging'] as bool?,
      );
    }
    final since = _sinceContact(now);
    final lost = since == null || since >= _timings.appAlarm;
    if (lost) {
      _loudness.reset();
      _crying.reset();
    }
    final nursery = link.nurseryState;
    value = ParentStatus(
      at: now,
      sinceContact: since,
      alarmAfter: _timings.appAlarm,
      level: db == null ? 0 : LoudnessJudge.shown(db),
      loudSince: _loudness.since,
      cryingSince: _crying.since,
      cryWatch: link.spotCrying ? _crying.watch : CryWatch.off,
      battery: batteryPercent(beat),
      charging: beat['charging'] as bool?,
      unpluggedAt: _battery.since,
      batteryLeft: _battery.timeLeft(now),
      // Sound alone is a choice, not a fault.
      cameraRunning: beat['cameraRunning'] == true,
      cameraWanted: nursery?.camera != CameraChoice.off,
      sinceFrame: _frameAt == null ? null : now.difference(_frameAt!),
      network: _lastGood == null ? null : Network.direct,
      weakSignal: link.loss > .05,
      alarmReady: _alarmReady,
      alarmTestedAt: alarmTestedAt,
      // The backup alarm rings from another process that cannot tell us, so
      // once it is due it counts as ringing until someone silences it.
      alarmRinging:
          lost &&
          !_silenced &&
          (_rang || (since != null && since >= _timings.deadMan)),
      listeningPhones: (beat['listening'] as int?) ?? 1,
      removed: link.problem == 'not_paired',
      offline: _offline,
      ownNetwork: ownNetwork(),
      cameraStuck: nursery?.cameraStuck ?? false,
      nightLight: nursery?.light.on ?? false,
      nightLightLevel: nursery != null && nursery.canDim
          ? nursery.light.level
          : null,
      nightLightFlash:
          nursery != null && nursery.hasFlash && nursery.hasScreenLight
          ? nursery.usesFlash
          : null,
      lightProblem: nursery?.lightProblem,
      nightBoost: nursery?.nightBoost ?? false,
      boostTooWarm: nursery?.boostTooWarm ?? false,
      abilities: {
        if (nursery?.hasLight ?? false) ParentAbility.nightLight,
        if (nursery != null && nursery.camera != CameraChoice.off)
          ParentAbility.switchCamera,
        if (nursery?.canBoost ?? false) ParentAbility.nightBoost,
      },
    );
  }

  Future<void> _lookForFrame() async {
    final frames = await link.framesDecoded();
    if (_frames == null) return;
    if (frames != null && frames != _framesSeen) {
      // The first count may be of pictures from the last time someone looked.
      if (_framesSeen != null || frames == 1) _frameAt = clock.now();
      _framesSeen = frames;
    }
    _publish();
  }

  @override
  void stop() => onStop?.call();

  @override
  void watch(bool on) {
    link.setWantVideo(on);
    _frames?.cancel();
    _frames = on
        ? Timer.periodic(
            const Duration(milliseconds: 500),
            (_) => unawaited(_lookForFrame().catchError((_) {})),
          )
        : null;
    _framesSeen = null;
    _frameAt = null;
    _publish();
  }

  @override
  void spotCrying(bool on) {
    link.spotCrying = on;
    onSpotCrying?.call(on);
    _crying.reset();
    _publish();
  }

  @override
  void silenceAlarm() => unawaited(host.acknowledge());

  @override
  void reconnect() => link.reconnect();

  @override
  void setNightLight(bool on) {
    final light = link.nurseryState?.light;
    if (light != null) link.setLight(light.copyWith(on: on));
  }

  @override
  void setNightLightLevel(double level) {
    final light = link.nurseryState?.light;
    if (light != null) link.setLight(light.copyWith(level: level));
  }

  @override
  void setNightLightFlash(bool flash) {
    final light = link.nurseryState?.light;
    if (light != null) link.setLight(light.copyWith(flash: flash));
  }

  @override
  void setNightBoost(bool on) => link.setNightBoost(on);

  @override
  void switchCamera() => link.switchCamera();

  // Not built yet, so not in [ParentStatus.abilities], and never offered.
  @override
  void hush(Duration time) => throw UnimplementedError();
  @override
  void setWhiteNoise(bool on) => throw UnimplementedError();
  @override
  void talk(bool on) => throw UnimplementedError();
}
