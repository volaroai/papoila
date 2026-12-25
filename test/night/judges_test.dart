import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:night_test/crying.dart';
import 'package:night_test/language.dart';
import 'package:night_test/night/battery_watch.dart';
import 'package:night_test/night/loudness.dart';
import 'package:night_test/night/real_setup.dart';
import 'package:night_test/parent/night_summary.dart';
import 'package:night_test/report.dart';
import 'package:night_test/setup/model.dart';

import '../support/fakes.dart';

void main() {
  final start = DateTime(2026, 12, 23, 21);
  DateTime at(int seconds) => start.add(Duration(seconds: seconds));

  group('loudness', () {
    test('is judged against how the room usually sounds', () {
      final judge = LoudnessJudge();
      for (var i = 0; i < 20; i++) {
        judge.add(at(i * 5), -40);
      }
      expect(judge.since, at(0), reason: 'loud for a room not yet known');
      judge.reset();
      final noisyFan = LoudnessJudge();
      for (var i = 0; i < 20; i++) {
        noisyFan.add(at(i * 5), -50);
      }
      noisyFan.add(at(100), -40);
      expect(noisyFan.since, isNull);
      noisyFan.add(at(105), -30);
      expect(noisyFan.since, at(105));
    });

    test('a breath does not end a noise, a quiet while does', () {
      final judge = LoudnessJudge()
        ..add(at(0), -70)
        ..add(at(5), -30)
        ..add(at(10), -70)
        ..add(at(15), -30);
      expect(judge.since, at(5));
      for (var i = 4; i < 7; i++) {
        judge.add(at(i * 5), -70);
      }
      expect(judge.since, isNull);
    });
  });

  group('crying', () {
    test('goes on through a breath and ends in a calm while', () {
      final judge = CryJudge()
        ..add(at(0), true)
        ..add(at(5), false)
        ..add(at(10), true)
        ..add(at(15), false)
        ..add(at(20), null);
      expect(judge.since, at(0));
      judge.add(at(25), false);
      expect(judge.since, isNull);
    });

    test('a phone that does not answer is not working', () {
      final judge = CryJudge()..add(at(0), null);
      expect(judge.watch, CryWatch.starting);
      judge
        ..add(at(5), null)
        ..add(at(10), null);
      expect(judge.watch, CryWatch.notWorking);
      judge.add(at(15), false);
      expect(judge.watch, CryWatch.on);
      for (var i = 4; i < 7; i++) {
        judge.add(at(i * 5), null);
      }
      expect(judge.watch, CryWatch.notWorking);
    });
  });

  test('the morning tells crying apart, and admits when nobody judged', () {
    List<NightSpan>? crying(bool? Function(int i) answer) => lastNight([
      LogEntry(at(0), 'parent_started', const {'appAlarm': 45}),
      for (var i = 1; i < 100; i++)
        LogEntry(at(i * 5), 'beat', {
          'i': i,
          'ok': true,
          'nurseryDb': -70,
          'crying': ?answer(i),
        }),
      LogEntry(at(500), 'stopped', const {}),
    ])!.crying;
    expect(crying((_) => null), isNull);
    expect(crying((_) => false), isEmpty);
    expect(crying((i) => i < 50 ? false : null), isNull);
    final once = crying((i) => i < 50 ? i >= 20 && i < 30 : null)!;
    expect(once.single.start, at(100));
    expect(once.single.length.inSeconds, closeTo(55, 10));
  });

  test('the battery is only estimated once it has drained', () {
    final watch = BatteryWatch()
      ..update(at(0), percent: 80, charging: true)
      ..update(at(60), percent: 80, charging: false);
    expect(watch.since, at(60));
    expect(watch.timeLeft(at(60)), isNull);
    watch.update(at(3660), percent: 70, charging: false);
    expect(watch.timeLeft(at(3660)), const Duration(hours: 7));
    watch.update(at(3700), percent: 70, charging: true);
    expect(watch.since, isNull);
  });

  group('tonight’s check', () {
    Map<CheckKind, CheckProblem?> check({
      Map<String, bool> phone = const {},
      Map<String, dynamic> beat = goodBeat,
      String? problem,
      bool inContact = true,
      bool reachable = true,
      bool waiting = false,
    }) => {
      for (final result in nightChecks(
        phone: phone,
        beat: beat,
        problem: problem,
        inContact: inContact,
        reachable: reachable,
        waiting: waiting,
      ))
        result.kind: result.problem,
    };

    test('passes only what was measured', () {
      expect(check().keys, unorderedEquals(CheckKind.values));
      expect(check().values, everyElement(isNull));
      expect(check(inContact: false, waiting: true), {CheckKind.alarm: null});
      expect(check(inContact: false), {
        CheckKind.alarm: null,
        CheckKind.connection: CheckProblem.noContact,
      });
    });

    test('says why the nursery phone turns this phone away', () {
      for (final (problem, shown) in const [
        ('not_paired', CheckProblem.notPaired),
        ('busy', CheckProblem.otherListening),
      ]) {
        final checks = check(inContact: false, waiting: true, problem: problem);
        expect(checks[CheckKind.connection], shown);
      }
    });

    test('no Wi-Fi is said at once, and only while there is no contact', () {
      final checks = check(inContact: false, reachable: false, waiting: true);
      expect(checks[CheckKind.connection], CheckProblem.noWifi);
      expect(check(reachable: false)[CheckKind.connection], isNull);
    });

    test('what the nursery phone does not say is not a pass', () {
      final checks = check(beat: {'db': null});
      expect(checks.containsKey(CheckKind.microphone), isFalse);
      expect(checks[CheckKind.charger], CheckProblem.unplugged);
      expect(checks[CheckKind.camera], CheckProblem.cameraOff);
      expect(checks[CheckKind.staysOpen], CheckProblem.mayClose);
    });

    test('names the reason an alarm would not wake', () {
      expect(
        check(phone: {'Exact alarms allowed': false})[CheckKind.alarm],
        CheckProblem.alarmNotAllowed,
      );
      expect(
        check(phone: {'Alarm volume at least half': false})[CheckKind.alarm],
        CheckProblem.alarmTooQuiet,
      );
    });
  });

  test('the morning is told from the log, noises and gaps included', () {
    final log = [
      LogEntry(at(0), 'parent_started', const {'appAlarm': 45}),
      for (var i = 1; i < 300; i++)
        if (i < 150 || i > 170)
          LogEntry(at(i * 5), 'beat', {
            'i': i,
            'ok': true,
            'nurseryDb': i >= 60 && i < 84 ? -25 : -70,
          }),
      LogEntry(at(1500), 'stopped', const {}),
    ];
    final night = lastNight(log)!;
    expect(night.loud, hasLength(1));
    expect(night.loud.single.start, at(300));
    expect(night.loud.single.length.inSeconds, closeTo(130, 10));
    expect(night.gaps, hasLength(1));
    expect(night.missed.inSeconds, closeTo(110, 10));
    expect(lastNight(const []), isNull);
  });

  test('the first language of the phone that the app speaks, else English', () {
    Locale pick(List<Locale> phone) => Language.resolve(phone, const []);
    expect(pick([const Locale('pt', 'PT')]), const Locale('pt'));
    expect(
      pick([const Locale('de'), const Locale('fr', 'BE')]).languageCode,
      'fr',
    );
    expect(pick([const Locale('de')]), const Locale('en'));
  });
}
