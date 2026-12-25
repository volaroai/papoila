import 'dart:async';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:night_test/host.dart';
import 'package:night_test/light.dart';
import 'package:night_test/link.dart';
import 'package:night_test/pairing/noise.dart';

const goodBeat = {
  'db': -60.0,
  'level': 82,
  'charging': true,
  'camera': 'rear',
  'cameraRunning': true,
  'allNight': true,
};

/// For links that never call anyone.
class FakeKey implements NoiseKey {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A phone that does as it is told and remembers it.
class FakeHost implements Host {
  final calls = <String>[];
  final raised = StreamController<Map<String, dynamic>>.broadcast();
  Map<String, bool> answers = {'Notifications allowed': true};
  String? language;
  Map<String, Object?>? card;
  String path = '/dev/null';
  String version = '1.2.0';

  @override
  Stream<Map<String, dynamic>> get events => raised.stream;
  @override
  Future<void> startNursery({required bool camera}) async =>
      calls.add('startNursery $camera');
  @override
  Future<void> startParent(
    AlarmTimings timings, {
    required bool backupNotification,
  }) async => calls.add('startParent ${timings.appAlarm.inSeconds}');
  @override
  Future<void> stop() async => calls.add('stop');
  @override
  Future<void> beat() async => calls.add('beat');
  @override
  Future<void> acknowledge() async => calls.add('acknowledge');
  @override
  Future<void> testAlarm() async => calls.add('testAlarm');
  @override
  Future<void> scheduleFault(Fault fault, Duration delay) async =>
      calls.add('fault ${fault.name} ${delay.inSeconds}');
  @override
  Future<Map<String, bool>> checks() async => answers;
  @override
  Future<void> fixCheck(String name) async => calls.add('fix $name');
  @override
  bool get canOpenWifi => true;
  @override
  Future<void> openWifi() async => calls.add('openWifi');
  @override
  bool get canMakeNetwork => true;
  NetworkQuestion? question;
  NetworkAnswer networkAnswer = NetworkAnswer.ready;
  @override
  Future<NetworkQuestion?> networkQuestion() async => question;
  @override
  Future<NetworkAnswer> makeNetwork(
    String name,
    String password, {
    required bool mayAsk,
  }) async {
    calls.add('makeNetwork $name${mayAsk ? '' : ' silently'}');
    return networkAnswer;
  }

  @override
  Future<(NetworkAnswer, String?)> joinNetwork(
    String name,
    String password,
  ) async {
    calls.add('joinNetwork $name');
    return (networkAnswer, networkAnswer == .ready ? '192.168.49.1' : null);
  }

  @override
  Future<void> leaveNetwork() async => calls.add('leaveNetwork');
  @override
  Future<Map<String, dynamic>> battery() async => goodBeat;
  @override
  Future<String> phoneName() async => 'Test phone';
  @override
  Future<String> appVersion() async => version;
  @override
  Future<void> openWebPage(String address) async => calls.add('open $address');
  @override
  Future<CaptureAnswer> captureAnswer(Capture capture) async =>
      CaptureAnswer.granted;
  @override
  Future<void> askToCapture(Capture capture, {bool refused = false}) async {}
  @override
  Future<bool> raiseAlarmVolume() async => true;
  @override
  Future<void> showCard(Map<String, Object?> card) async => this.card = card;
  @override
  Future<void> setLanguage(String? code) async => language = code;
  @override
  Future<int> flashLevels({required bool rearFilms}) async => 1;
  @override
  Future<void> torch(double? level) async => calls.add('torch $level');
  @override
  Future<void> film(String track, {double? flash, required bool night}) async =>
      calls.add('film flash $flash night $night');
  @override
  bool get canBrighten => true;
  @override
  Future<void> brighten(String? track) async => calls.add('brighten $track');
  @override
  Future<void> spotCrying(String? track) async =>
      calls.add('spotCrying $track');
  @override
  Future<double?> cryScore() async => null;
  @override
  Future<void> screenLight(double? level) async {}
  @override
  Future<void> log(String event, [Map<String, dynamic> data = const {}]) async {
    if (event.endsWith('_error')) calls.add('$event $data');
  }

  @override
  Future<String> logPath() async => path;
  @override
  Future<void> clearLog() async => File(path).writeAsStringSync('');
}

/// The parent's side of a connection, with the nursery played by the test.
class FakeParentLink extends ParentLink {
  FakeParentLink(FakeHost host)
    : super(
        host: host,
        key: FakeKey(),
        nurseryKey: 'nursery',
        places: () => const Stream.empty(),
      );

  int? frames;

  @override
  Future<void> start() async {}
  @override
  Future<void> stop() async {}
  @override
  Future<int?> framesDecoded() async => frames;

  void arrive([Map<String, dynamic> changes = const {}]) {
    nursery = {...goodBeat, ...changes};
    lastGood = clock.now();
    problem = null;
    notifyListeners();
  }

  void describe(NurseryState state) {
    nurseryState = state;
    notifyListeners();
  }
}

/// The nursery's side, with the parent played by the test.
class FakeNurseryLink extends NurseryLink {
  FakeNurseryLink(FakeHost host, {super.camera = CameraChoice.rear})
    : described = NurseryState(camera: camera, flashLevels: 1),
      super(host: host, key: FakeKey(), knows: (_) => true);

  NurseryState described;
  int counted = 0;
  final asked = <String>[];

  @override
  NurseryState get state => described;
  @override
  int get beats => counted;
  @override
  Future<void> start() async {}
  @override
  Future<void> stop() async {}
  @override
  Future<void> switchCamera() async => asked.add('switchCamera');
  @override
  Future<void> setLight(Light light) async => asked.add(
    'light ${light.on} ${light.flash ? 'flash' : light.colour.name}',
  );

  void beatNow({double? db = -60, bool heard = true}) {
    counted++;
    battery = goodBeat;
    microphoneDb = db;
    if (heard) heardAt['parent'] = clock.now();
    notifyListeners();
  }
}
