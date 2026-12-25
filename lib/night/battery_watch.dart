/// Follows a battery that has lost its charger.
class BatteryWatch {
  DateTime? since;
  int? _startPercent;
  int? percent;

  void update(DateTime at, {required int? percent, required bool? charging}) {
    this.percent = percent;
    if (charging != false) {
      since = null;
      _startPercent = null;
      return;
    }
    since ??= at;
    _startPercent ??= percent;
  }

  /// Null until enough has drained to say. A guess here could cost a night.
  Duration? timeLeft(DateTime now) {
    final since = this.since, start = _startPercent, percent = this.percent;
    if (since == null || start == null || percent == null) return null;
    final used = start - percent;
    if (used < 3) return null;
    return now.difference(since) * (percent / used);
  }
}
