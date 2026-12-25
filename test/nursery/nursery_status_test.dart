import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:night_test/l10n/app_text.dart';
import 'package:night_test/nursery/nursery_samples.dart';
import 'package:night_test/nursery/nursery_status.dart';
import 'package:night_test/nursery/nursery_words.dart';

void main() {
  final now = DateTime(2026, 12, 23, 3, 12);
  final samples = nurserySamples(NurseryDevice.android, now);
  final listening = samples['listening']!;
  final words = NurseryWords(lookupAppText(const Locale('en')), (_) => '03:11');

  test('listening turns into checking, then no contact, by age alone', () {
    NurseryHealth after(int seconds) =>
        listening.healthAt(now.add(Duration(seconds: seconds)));
    expect(after(10), NurseryHealth.listening);
    expect(after(11), NurseryHealth.checking);
    expect(after(44), NurseryHealth.checking);
    // Everything stopped at once, so the cause is on this phone.
    expect(after(45), NurseryHealth.microphoneStopped);
    expect(samples['no_contact']!.healthAt(now), NurseryHealth.noContact);
  });

  test('never listening before the first sound or the first answer', () {
    for (final (sound, parent) in [(null, now), (now, null)]) {
      final status = NurseryStatus(
        device: NurseryDevice.android,
        soundAt: sound,
        parentAt: parent,
      );
      expect(status.healthAt(now), isNot(NurseryHealth.listening));
    }
  });

  test('a clock set back an hour does not count as contact', () {
    expect(
      listening.healthAt(now.subtract(const Duration(hours: 1))),
      isNot(NurseryHealth.listening),
    );
  });

  test('the notification never reassures unless the room is heard', () {
    for (final MapEntry(key: name, value: status) in samples.entries) {
      final health = status.healthAt(now);
      final (:title, :body) = words.notification(status, health);
      final reassures =
          title.contains('are on') || body.contains('turn this screen off');
      expect(
        reassures,
        health == NurseryHealth.listening &&
            !name.contains('unplugged') &&
            !name.contains('camera'),
        reason: '$name: $title. $body',
      );
    }
  });

  test('battery time is rounded down', () {
    String detail(Duration left) => words.battery(
      Unplugged(since: now, batteryPercent: 61, timeLeft: left),
    );
    expect(detail(const Duration(minutes: 179)), contains('about 2 hours'));
    expect(detail(const Duration(minutes: 119)), contains('about 1 hour'));
    expect(detail(const Duration(minutes: 59)), contains('about 50 minutes'));
    expect(detail(const Duration(minutes: 9)), contains('almost empty'));
  });
}
