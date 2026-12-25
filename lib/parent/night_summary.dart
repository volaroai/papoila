import 'package:flutter/foundation.dart';

import '../crying.dart';
import '../night/loudness.dart';
import '../report.dart';

/// A stretch of the night: a noise, or a gap when nothing could be heard.
@immutable
class NightSpan {
  const NightSpan(this.start, this.length);

  final DateTime start;
  final Duration length;
}

/// What the morning report tells the parent.
@immutable
class NightSummary {
  const NightSummary({
    required this.start,
    required this.end,
    this.loud = const [],
    this.crying,
    this.gaps = const [],
  });

  final DateTime start;
  final DateTime end;

  /// In order of time.
  final List<NightSpan> loud;
  final List<NightSpan> gaps;

  /// When it sounded like crying. Null when nothing was noticed and the
  /// nursery phone was not judging it for the whole night, because then nobody
  /// can say that there was none.
  final List<NightSpan>? crying;

  Duration get length => end.difference(start);
  Duration get missed =>
      gaps.fold(Duration.zero, (total, gap) => total + gap.length);
  Duration get heard => length - missed;
  NightSpan? get longestLoud => _longest(loud);
  NightSpan? get longestCrying => _longest(crying ?? const []);

  static NightSpan? _longest(List<NightSpan> spans) => spans.isEmpty
      ? null
      : spans.reduce((a, b) => b.length > a.length ? b : a);
}

/// The last night in the log, or null if there is none.
NightSummary? lastNight(List<LogEntry> log) {
  final report = analyze(log).lastOrNull;
  if (report == null) return null;
  final loudness = LoudnessJudge();
  final cries = CryJudge();
  final loud = _Spans();
  final crying = _Spans();
  DateTime? lastBeat;
  var beats = 0, judged = 0;

  for (final entry in log) {
    if (entry.event != 'beat' || entry.at.isBefore(report.start)) continue;
    final db = entry.data['nurseryDb'] as num?;
    if (entry.data['ok'] != true || db == null) continue;
    final before = lastBeat;
    if (before != null && entry.at.difference(before) > gapAfter) {
      loud.follow(null, before);
      crying.follow(null, before);
      loudness.reset();
      cries.reset();
    }
    loudness.add(entry.at, db.toDouble());
    loud.follow(loudness.since, entry.at);
    final cry = entry.data['crying'] as bool?;
    cries.add(entry.at, cry);
    crying.follow(cries.since, entry.at);
    beats++;
    if (cry != null) judged++;
    lastBeat = entry.at;
  }
  if (lastBeat case final at?) {
    loud.follow(null, at);
    crying.follow(null, at);
  }
  return NightSummary(
    start: report.start,
    end: report.end,
    loud: loud.done,
    crying: crying.done.isEmpty && judged < beats * .9 ? null : crying.done,
    gaps: [for (final gap in report.gaps) NightSpan(gap.from, gap.length)],
  );
}

/// Turns "since when" at each heartbeat into stretches of the night.
class _Spans {
  final done = <NightSpan>[];
  DateTime? _began;

  void follow(DateTime? since, DateTime at) {
    if (since != null) {
      _began ??= since;
    } else if (_began case final start?) {
      done.add(NightSpan(start, at.difference(start)));
      _began = null;
    }
  }
}
