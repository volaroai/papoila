import 'package:flutter_test/flutter_test.dart';
import 'package:night_test/report.dart';

void main() {
  final night = DateTime(2026, 1, 1, 22);

  LogEntry at(int seconds, String event, [Map<String, dynamic>? data]) =>
      LogEntry(night.add(Duration(seconds: seconds)), event, data ?? {});

  List<LogEntry> beats(int from, int to) => [
    for (var s = from; s <= to; s += 5) at(s, 'beat', {'ok': true}),
  ];

  List<LogEntry> room(int from, int to, double db) => [
    for (var s = from; s <= to; s += 5) at(s, 'nursery_beat', {'db': db}),
  ];

  final start = at(0, 'parent_started', {'appAlarm': 45});

  test('a clean night passes', () {
    final report = analyze([start, ...beats(5, 3600), at(3602, 'stopped')]);
    expect(report.single.passed, isTrue);
    expect(report.single.gaps, isEmpty);
    expect(report.single.monitored, const Duration(seconds: 3602));
  });

  test('a short gap recovers, and an unhealthy beat does not close it', () {
    final report = analyze([
      start,
      ...beats(5, 100),
      at(110, 'beat', {'ok': false, 'problem': 'audio_stalled'}),
      ...beats(130, 200),
      at(201, 'stopped'),
    ]).single;
    expect(report.gaps.single.verdict, Verdict.recovered);
    expect(report.gaps.single.length, const Duration(seconds: 30));
    expect(report.passed, isTrue);
  });

  test('a long gap needs an alarm', () {
    List<NightReport> withEvents(List<LogEntry> events) => analyze([
      start,
      ...beats(5, 100),
      ...events,
      ...beats(400, 500),
      at(501, 'stopped'),
    ]);
    expect(withEvents([]).single.passed, isFalse);
    final gap = withEvents([at(145, 'app_alarm'), at(250, 'deadman_fired')])
        .single
        .gaps
        .single;
    expect(gap.alarm, 'app');
    expect(gap.alarmAfter, const Duration(seconds: 45));
  });

  test('a dead app fails unless something proves the phone rang', () {
    final parent = [start, ...beats(5, 100), at(102, 'fault')];
    final silent = room(0, 600, -60);
    expect(analyze(parent, nursery: silent).single.passed, isFalse);

    final heard = [...room(0, 275, -60), ...room(280, 600, -20)];
    final gap = analyze(parent, nursery: heard).single.gaps.single;
    expect(gap.alarm, 'heardInNursery');
    expect(gap.alarmAfter, const Duration(seconds: 180));
  });

  test('a log that stops seconds after the app died is not a pass', () {
    final report = analyze([start, ...beats(5, 100), at(102, 'fault')]).single;
    expect(report.passed, isFalse);
  });

  test('one loud moment in the nursery is not an alarm', () {
    final parent = [start, ...beats(5, 100)];
    final cough = [
      ...room(0, 275, -60),
      ...room(280, 280, -20),
      ...room(285, 600, -60),
    ];
    expect(analyze(parent, nursery: cough).single.passed, isFalse);
  });

  test('an app that died and was reopened in the morning fails', () {
    final report = analyze([
      start,
      ...beats(5, 100),
      at(30000, 'process_started'),
    ]).single;
    expect(report.passed, isFalse);
    expect(report.gaps.single.length, const Duration(seconds: 29900));
  });

  test('sessions are separate and a cut line is skipped', () {
    const text =
        '{"t":1000,"e":"parent_started","appAlarm":45}\n'
        '{"t":2000,"e":"stopped"}\n'
        '{"t":9000,"e":"parent_started","appAlarm":45}\n'
        '{"t":9500,"e":"be';
    expect(LogEntry.parse(text), hasLength(3));
    expect(analyze(LogEntry.parse(text)), hasLength(2));
  });
}
