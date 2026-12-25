import 'dart:convert';
import 'dart:math';

/// One line of the night log. Kotlin and Swift write these too.
class LogEntry {
  LogEntry(this.at, this.event, this.data);

  /// Skips a line cut short by the process dying in the middle of a write.
  static List<LogEntry> parse(String text) {
    final entries = <LogEntry>[];
    for (final line in const LineSplitter().convert(text)) {
      try {
        final json = jsonDecode(line) as Map<String, dynamic>;
        entries.add(
          LogEntry(
            DateTime.fromMillisecondsSinceEpoch(json['t'] as int),
            json['e'] as String,
            json,
          ),
        );
      } on FormatException {
        continue;
      }
    }
    return entries;
  }

  final DateTime at;
  final String event;
  final Map<String, dynamic> data;
}

enum Verdict {
  /// Contact came back before an alarm was due.
  recovered,

  /// The log proves an alarm sounded.
  alarmed,

  /// An alarm was due and nothing shows it sounded.
  noAlarm,
}

class Gap {
  Gap(this.from, this.to, this.verdict, this.alarm, this.alarmAfter);

  final DateTime from;
  final DateTime to;
  final Verdict verdict;

  /// Which layer woke the parent first: app, deadMan or heardInNursery.
  final String? alarm;
  final Duration? alarmAfter;

  Duration get length => to.difference(from);
}

class NightReport {
  NightReport(this.start, this.end, this.gaps);

  final DateTime start;
  final DateTime end;
  final List<Gap> gaps;

  Duration get monitored =>
      end.difference(start) -
      gaps.fold(Duration.zero, (sum, gap) => sum + gap.length);

  bool get passed => gaps.every((gap) => gap.verdict != Verdict.noAlarm);
}

const gapAfter = Duration(seconds: 15);
const _alarmEvents = {
  'app_alarm': 'app',
  'deadman_fired': 'deadMan',
  'deadman_stopped': 'deadMan',
};

/// Builds one report per parent session in [parent].
///
/// A dead iPhone app cannot record that its system alarm rang. Pass the
/// [nursery] log of a phone in the same room and its microphone is the witness.
List<NightReport> analyze(
  List<LogEntry> parent, {
  List<LogEntry> nursery = const [],
}) {
  final reports = <NightReport>[];
  for (var i = 0; i < parent.length; i++) {
    if (parent[i].event != 'parent_started') continue;
    var last = i;
    while (last + 1 < parent.length &&
        parent[last + 1].event != 'parent_started') {
      last++;
      if (parent[last].event == 'stopped') break;
    }
    reports.add(_analyzeSession(parent.sublist(i, last + 1), nursery));
  }
  return reports;
}

NightReport _analyzeSession(List<LogEntry> session, List<LogEntry> nursery) {
  final start = session.first.at;
  final alarmDue = Duration(
    seconds: (session.first.data['appAlarm'] as int?) ?? 45,
  );
  // A log that ends without a stop means the app died, and the night went on
  // without it for at least as long as the nursery phone kept logging.
  final died = session.last.event != 'stopped';
  var end = session.last.at;
  if (died && nursery.isNotEmpty && nursery.last.at.isAfter(end)) {
    end = nursery.last.at;
  }
  final good = [
    start,
    for (final entry in session)
      if (entry.event == 'beat' && entry.data['ok'] == true) entry.at,
    end,
  ];
  final gaps = <Gap>[];
  for (var i = 1; i < good.length; i++) {
    final from = good[i - 1], to = good[i];
    final length = to.difference(from);
    // The gap that begins when an app dies never closes, however little of it
    // the log shows.
    final open = died && i == good.length - 1;
    if (length <= gapAfter && !open) continue;
    final (alarm, at) = _firstAlarm(session, nursery, from, to);
    final verdict = alarm != null
        ? Verdict.alarmed
        : !open && length <= alarmDue + const Duration(seconds: 5)
        ? Verdict.recovered
        : Verdict.noAlarm;
    gaps.add(Gap(from, to, verdict, alarm, at?.difference(from)));
  }
  return NightReport(start, end, gaps);
}

(String?, DateTime?) _firstAlarm(
  List<LogEntry> session,
  List<LogEntry> nursery,
  DateTime from,
  DateTime to,
) {
  bool inGap(LogEntry entry) =>
      !entry.at.isBefore(from) && !entry.at.isAfter(to);
  for (final entry in session.where(inGap)) {
    final alarm = _alarmEvents[entry.event];
    if (alarm != null) return (alarm, entry.at);
  }
  final heard = _heardAlarm(nursery, from, to);
  return heard == null ? (null, null) : ('heardInNursery', heard);
}

/// First of two loud heartbeats in a row, well above the room before the gap.
DateTime? _heardAlarm(List<LogEntry> nursery, DateTime from, DateTime to) {
  double? level(LogEntry entry) => (entry.data['db'] as num?)?.toDouble();
  final beats = nursery
      .where((entry) => entry.event == 'nursery_beat' && level(entry) != null)
      .toList();
  final before = [
    for (final beat in beats)
      if (beat.at.isBefore(from) &&
          from.difference(beat.at) < const Duration(minutes: 5))
        level(beat)!,
  ]..sort();
  final room = before.isEmpty ? -60.0 : before[before.length ~/ 2];
  final threshold = max(-45.0, room + 15);
  for (var i = 1; i < beats.length; i++) {
    final first = beats[i - 1], second = beats[i];
    if (first.at.isBefore(from) || second.at.isAfter(to)) continue;
    if (level(first)! >= threshold && level(second)! >= threshold) {
      return first.at;
    }
  }
  return null;
}

String describe(Duration duration) {
  final hours = duration.inHours;
  final minutes = duration.inMinutes % 60;
  final seconds = duration.inSeconds % 60;
  if (hours > 0) return '$hours h $minutes min';
  if (minutes > 0) return '$minutes min $seconds s';
  return '$seconds s';
}

String _clock(DateTime time) => [
  time.hour,
  time.minute,
  time.second,
].map((n) => '$n'.padLeft(2, '0')).join(':');

String describeReport(NightReport report) {
  final lines = [
    '${report.passed ? 'PASS' : 'FAIL'}: monitored '
        '${describe(report.monitored)} between ${_clock(report.start)} and '
        '${_clock(report.end)}, ${report.gaps.length} gaps',
  ];
  for (final gap in report.gaps) {
    final result = switch (gap.verdict) {
      Verdict.recovered => 'recovered before an alarm was due',
      Verdict.alarmed =>
        '${switch (gap.alarm) {
          'app' => 'app alarm',
          'deadMan' => 'backup alarm',
          _ => 'alarm heard by the nursery phone',
        }} after ${describe(gap.alarmAfter!)}',
      Verdict.noAlarm => 'NO ALARM RECORDED',
    };
    lines.add('  ${_clock(gap.from)}  ${describe(gap.length)}: $result');
  }
  return lines.join('\n');
}
