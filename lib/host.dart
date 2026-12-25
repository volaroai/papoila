import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/services.dart';

/// When each alarm layer acts, counted from the last good heartbeat.
class AlarmTimings {
  const AlarmTimings({
    required this.appAlarm,
    required this.deadMan,
    required this.rearm,
  });

  static const night = AlarmTimings(
    appAlarm: Duration(seconds: 45),
    deadMan: Duration(seconds: 180),
    rearm: Duration(seconds: 60),
  );

  static const quickCheck = AlarmTimings(
    appAlarm: Duration(seconds: 20),
    deadMan: Duration(seconds: 60),
    rearm: Duration(seconds: 15),
  );

  /// The app rings this long after contact is lost, while it is still alive.
  final Duration appAlarm;

  /// The system alarm is set this far ahead each time it is postponed.
  final Duration deadMan;

  /// How often it is postponed. If the app dies, the phone therefore rings
  /// between [deadMan] minus [rearm] and [deadMan] after the last heartbeat.
  final Duration rearm;
}

enum Fault { none, kill, freeze }

/// What the names in [Host.checks] are about. Each system has its own names,
/// and leaves out what it does not need.
enum HostCheck {
  notifications({'Notifications allowed'}),
  alarms({
    'Exact alarms allowed',
    'Full-screen alarm allowed',
    'System alarms allowed',
  }),
  background({'Battery use unrestricted', 'Low Power Mode off'}),
  volume({'Alarm volume at least half', 'Volume at least half'}),
  disturb({'Do Not Disturb lets alarms through'});

  const HostCheck(this.names);

  final Set<String> names;

  /// Everything between losing contact and waking the parent.
  static const alarmPath = [notifications, alarms, volume, disturb];
}

extension HostChecks on Map<String, bool> {
  Iterable<String> failing(HostCheck check) =>
      check.names.where((name) => this[name] == false);

  bool inOrder(HostCheck check) => failing(check).isEmpty;
}

/// Null when the phone cannot tell.
int? batteryPercent(Map<String, dynamic> battery) {
  final level = battery['level'] as int?;
  return level == null || level < 0 ? null : level;
}

enum Capture { microphone, camera }

/// What Android asks the person before a phone may make its own network.
enum NetworkQuestion {
  /// Up to Android 12. The app never looks up where the phone is.
  location,
  nearby,
}

/// How an attempt to make or join a private network ended.
enum NetworkAnswer {
  ready,

  /// The phone's Wi-Fi is switched off, and only a person can change that.
  wifiOff,

  /// The person, or the system, said no.
  notAllowed,

  /// On the joining phone also when the person didn't confirm. Android doesn't
  /// tell the two apart.
  failed,
}

enum CaptureAnswer {
  granted,
  notAsked,

  /// Only the system settings can change it now.
  refused,
}

/// What the operating system does for us. Everything that must survive a
/// frozen or dead Dart side lives behind this, in Kotlin and Swift.
abstract class Host {
  /// Alarm and audio events raised by the native side.
  Stream<Map<String, dynamic>> get events;

  Future<void> startNursery({required bool camera});
  Future<void> startParent(
    AlarmTimings timings, {
    required bool backupNotification,
  });
  Future<void> stop();

  /// Contact is good right now. Postpones every alarm.
  Future<void> beat();

  /// Silences a ringing alarm. Alarms arm again at the next [beat].
  Future<void> acknowledge();
  Future<void> testAlarm();
  Future<void> scheduleFault(Fault fault, Duration delay);

  /// Name of each thing the night depends on, and whether it is in order.
  Future<Map<String, bool>> checks();
  Future<void> fixCheck(String name);

  /// Whether [openWifi] leads anywhere. An iPhone app may only open its own
  /// settings.
  bool get canOpenWifi;
  Future<void> openWifi();

  /// Whether this phone can do without any Wi-Fi around. See
  /// `docs/without-wifi.md`.
  bool get canMakeNetwork;

  /// What [makeNetwork] will ask first. Null when it was allowed already.
  Future<NetworkQuestion?> networkQuestion();

  /// Makes a small Wi-Fi of this phone's own, and keeps it until
  /// [leaveNetwork]. Without [mayAsk] it never puts a question on the screen.
  Future<NetworkAnswer> makeNetwork(
    String name,
    String password, {
    required bool mayAsk,
  });

  /// Connects to the one that the nursery phone made, for this app alone, and
  /// goes back to it after every loss. Also gives the nursery phone's address
  /// there, when the system knows it.
  Future<(NetworkAnswer, String?)> joinNetwork(String name, String password);
  Future<void> leaveNetwork();
  Future<Map<String, dynamic>> battery();

  /// What the owner calls this phone, or its model.
  Future<String> phoneName();

  /// The version that is installed, such as `1.2.0`.
  Future<String> appVersion();

  /// Opens this address in the browser.
  Future<void> openWebPage(String address);

  Future<CaptureAnswer> captureAnswer(Capture capture);

  /// Asks, or opens the system settings if the answer was already no. Returns
  /// before the person has answered. [refused] says that something else, such
  /// as the code scanner, has asked already and was told no.
  Future<void> askToCapture(Capture capture, {bool refused = false});

  /// One step louder. False when the alarm is already as loud as it goes, or
  /// when only the volume buttons can change it.
  Future<bool> raiseAlarmVolume();

  /// Draws the lock screen card of a night that is running. See `RoomCard`.
  Future<void> showCard(Map<String, Object?> card);

  /// The language of notifications and alarms. Null follows the phone.
  Future<void> setLanguage(String? code);

  /// Brightness steps of the rear flash: 0 without one, 1 for on or off only.
  /// They can differ while the rear camera films.
  Future<int> flashLevels({required bool rearFilms});

  /// Lights the flash while the rear camera isn't filming, from 0 (dimmest) to
  /// 1. Null puts it out.
  Future<void> torch(double? level);

  /// Sets up the camera that films this track. [flash] is like the level of
  /// [torch], for the rear camera only. [night] lets the camera gather light
  /// for longer over each picture.
  Future<void> film(String track, {double? flash, required bool night});

  /// Whether [brighten] works on this phone.
  bool get canBrighten;

  /// Evens out the grain in what this camera track sends, and lifts its
  /// shadows. Null stops.
  Future<void> brighten(String? track);

  /// Wakes the screen and holds this brightness. Null hands it back.
  Future<void> screenLight(double? level);

  /// Listens for crying in this microphone track, on this phone. Null stops.
  Future<void> spotCrying(String? track);

  /// How much it sounded like crying since the last call, from 0 to 1. Null
  /// when the phone cannot tell.
  Future<double?> cryScore();

  Future<void> log(String event, [Map<String, dynamic> data = const {}]);
  Future<String> logPath();
  Future<void> clearLog();
}

class NativeHost implements Host {
  NativeHost() {
    _channel.setMethodCallHandler((call) async {
      _events.add((call.arguments as Map).cast<String, dynamic>());
    });
  }

  static const _channel = MethodChannel('night_test/host');
  final _events = StreamController<Map<String, dynamic>>.broadcast();

  @override
  Stream<Map<String, dynamic>> get events => _events.stream;

  @override
  Future<void> startNursery({required bool camera}) =>
      _channel.invokeMethod('startNursery', {'camera': camera});

  @override
  Future<void> startParent(
    AlarmTimings timings, {
    required bool backupNotification,
  }) => _channel.invokeMethod('startParent', {
    'appAlarm': timings.appAlarm.inSeconds,
    'deadMan': timings.deadMan.inSeconds,
    'rearm': timings.rearm.inSeconds,
    'backupNotification': backupNotification,
  });

  @override
  Future<void> stop() => _channel.invokeMethod('stop');

  @override
  Future<void> beat() => _channel.invokeMethod('beat');

  @override
  Future<void> acknowledge() => _channel.invokeMethod('acknowledge');

  @override
  Future<void> testAlarm() => _channel.invokeMethod('testAlarm');

  @override
  Future<void> scheduleFault(Fault fault, Duration delay) => _channel
      .invokeMethod('fault', {'kind': fault.name, 'after': delay.inSeconds});

  @override
  Future<Map<String, bool>> checks() async =>
      (await _channel.invokeMapMethod<String, bool>('checks'))!;

  @override
  Future<void> fixCheck(String name) =>
      _channel.invokeMethod('fixCheck', {'name': name});

  @override
  bool get canOpenWifi => Platform.isAndroid;

  @override
  Future<void> openWifi() => _channel.invokeMethod('openWifi');

  @override
  bool get canMakeNetwork => Platform.isAndroid;

  @override
  Future<NetworkQuestion?> networkQuestion() async => NetworkQuestion.values
      .asNameMap()[await _channel.invokeMethod<String>('networkQuestion')];

  @override
  Future<NetworkAnswer> makeNetwork(
    String name,
    String password, {
    required bool mayAsk,
  }) async => NetworkAnswer.values.byName(
    (await _channel.invokeMethod<String>('makeNetwork', {
      'name': name,
      'password': password,
      'mayAsk': mayAsk,
    }))!,
  );

  @override
  Future<(NetworkAnswer, String?)> joinNetwork(
    String name,
    String password,
  ) async {
    final result = (await _channel.invokeMapMethod<String, String?>(
      'joinNetwork',
      {'name': name, 'password': password},
    ))!;
    return (NetworkAnswer.values.byName(result['answer']!), result['address']);
  }

  @override
  Future<void> leaveNetwork() async {
    if (canMakeNetwork) await _channel.invokeMethod<void>('leaveNetwork');
  }

  @override
  Future<Map<String, dynamic>> battery() async =>
      (await _channel.invokeMapMethod<String, dynamic>('battery'))!;

  @override
  Future<String> phoneName() async =>
      (await _channel.invokeMethod<String>('phoneName'))!;

  @override
  Future<String> appVersion() async =>
      (await _channel.invokeMethod<String>('appVersion'))!;

  @override
  Future<void> openWebPage(String address) =>
      _channel.invokeMethod('openWebPage', {'address': address});

  @override
  Future<CaptureAnswer> captureAnswer(Capture capture) async =>
      CaptureAnswer.values.byName(
        (await _channel.invokeMethod<String>('captureAnswer', {
          'name': capture.name,
        }))!,
      );

  @override
  Future<void> askToCapture(Capture capture, {bool refused = false}) => _channel
      .invokeMethod('askToCapture', {'name': capture.name, 'refused': refused});

  @override
  Future<bool> raiseAlarmVolume() async =>
      (await _channel.invokeMethod<bool>('raiseAlarmVolume'))!;

  @override
  Future<void> showCard(Map<String, Object?> card) =>
      _channel.invokeMethod('card', card);

  @override
  Future<void> setLanguage(String? code) =>
      _channel.invokeMethod('setLanguage', {'code': code});

  @override
  Future<int> flashLevels({required bool rearFilms}) async => (await _channel
      .invokeMethod<int>('flashLevels', {'rearFilms': rearFilms}))!;

  @override
  Future<void> torch(double? level) =>
      _channel.invokeMethod('torch', {'level': level});

  @override
  Future<void> film(String track, {double? flash, required bool night}) =>
      _channel.invokeMethod('film', {
        'track': track,
        'flash': flash,
        'night': night,
      });

  @override
  bool get canBrighten => Platform.isAndroid;

  @override
  Future<void> brighten(String? track) =>
      _channel.invokeMethod('brighten', {'track': track});

  @override
  Future<void> screenLight(double? level) =>
      _channel.invokeMethod('screenLight', {'level': level});

  @override
  Future<void> spotCrying(String? track) =>
      _channel.invokeMethod('spotCrying', {'track': track});

  @override
  Future<double?> cryScore() => _channel.invokeMethod<double>('cryScore');

  @override
  Future<void> log(String event, [Map<String, dynamic> data = const {}]) =>
      _channel.invokeMethod('log', {'event': event, 'data': data});

  @override
  Future<String> logPath() async =>
      (await _channel.invokeMethod<String>('logPath'))!;

  @override
  Future<void> clearLog() => _channel.invokeMethod('clearLog');
}
