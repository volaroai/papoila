import 'package:flutter_test/flutter_test.dart';
import 'package:night_test/link.dart';

void main() {
  Map<String, num> stats(double energy, double seconds) => {
    'totalAudioEnergy': energy,
    'totalSamplesDuration': seconds,
  };

  test('measures the level since the previous reading', () {
    final meter = LevelMeter();
    expect(meter.read(stats(5, 10)), isNull);
    expect(meter.read(stats(5.05, 15)), closeTo(-20, 0.01));
    expect(meter.read(stats(5.05, 20)), -120);
    expect(meter.read(stats(5.05, 20)), isNull, reason: 'no new samples');
    expect(meter.read(stats(0, 1)), isNull, reason: 'a new connection');
  });

  test('a quiet room is fine', () {
    final judge = HeartbeatJudge();
    for (var i = 0; i < 100; i++) {
      expect(judge.problem(microphoneDb: -75, packets: i * 250), isNull);
    }
  });

  test('a dead microphone is a problem after 30 seconds', () {
    final judge = HeartbeatJudge();
    final problems = [
      for (var i = 0; i < 7; i++)
        judge.problem(microphoneDb: -120, packets: i * 250),
    ];
    expect(problems.take(5), everyElement(isNull));
    expect(problems.skip(5), everyElement('microphone_silent'));
  });

  test('beats without sound arriving are a problem', () {
    final judge = HeartbeatJudge();
    expect(judge.problem(microphoneDb: -50, packets: null), 'no_audio_stream');
    expect(judge.problem(microphoneDb: -50, packets: 250), isNull);
    expect(judge.problem(microphoneDb: -50, packets: 250), 'audio_stalled');
    expect(judge.problem(microphoneDb: -50, packets: 500), isNull);
  });
}
