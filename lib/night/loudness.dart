import 'dart:collection';
import 'dart:math' as math;

/// Decides when a room is loud, from the average level of each heartbeat.
///
/// "Loud" is well above how this room usually sounds, because microphones
/// differ too much between phones for one fixed level.
class LoudnessJudge {
  static const _aboveRoom = 15.0;
  static const _neverLoudBelow = -45.0;
  static const _roomBeats = 60; // 5 minutes

  /// Quiet heartbeats in a row that end a noise, so a breath does not.
  static const _quietToEnd = 3;

  final _room = ListQueue<double>();
  int _quiet = 0;

  /// When the noise began. Null while the room is quiet.
  DateTime? since;

  double get _usual {
    if (_room.isEmpty) return -60;
    final sorted = _room.toList()..sort();
    return sorted[sorted.length ~/ 2];
  }

  /// Takes one heartbeat, measured in dB below the loudest possible.
  void add(DateTime at, double db) {
    if (db >= math.max(_neverLoudBelow, _usual + _aboveRoom)) {
      since ??= at;
      _quiet = 0;
      return;
    }
    if (since != null && ++_quiet >= _quietToEnd) since = null;
    // Crying must not become what this room usually sounds like.
    if (since != null) return;
    _room.add(db);
    if (_room.length > _roomBeats) _room.removeFirst();
  }

  /// After a gap nobody knows whether the same noise went on.
  void reset() {
    since = null;
    _quiet = 0;
  }

  /// From 0 to 1, for the rings around the circle.
  static double shown(double db) => ((db + 70) / 50).clamp(0, 1);
}
