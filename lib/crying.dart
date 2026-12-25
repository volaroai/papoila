import 'dart:io';

/// Whether the nursery phone tells crying from other sounds. Its answer only
/// ever labels a sound: every alert is decided without it.
enum CryWatch {
  off,

  /// Asked for, and the nursery phone has not answered yet.
  starting,
  on,

  /// Asked for, and the nursery phone cannot.
  notWorking,
}

/// A heartbeat with a higher score than this sounded like crying.
///
/// Each phone has its own model. Android's level is measured, see
/// docs/cry-detection.md. The iPhone's is a guess until it has been tried.
final double cryScoreNeeded = Platform.isIOS ? .5 : .3;

/// Follows crying through the heartbeats.
class CryJudge {
  /// Heartbeats in a row without crying that end it, so a breath does not.
  static const _calmToEnd = 3;
  static const _silentToFail = 3;

  int _calm = 0;
  int _unanswered = 0;
  bool _answered = false;

  /// When the crying began. Null while there is none.
  DateTime? since;

  CryWatch get watch => _answered
      ? CryWatch.on
      : _unanswered >= _silentToFail
      ? CryWatch.notWorking
      : CryWatch.starting;

  /// Takes one heartbeat. Null means that the nursery phone could not tell.
  void add(DateTime at, bool? crying) {
    if (crying == null) {
      if (++_unanswered >= _silentToFail) _answered = false;
    } else {
      _unanswered = 0;
      _answered = true;
    }
    if (crying ?? false) {
      since ??= at;
      _calm = 0;
    } else if (since != null && ++_calm >= _calmToEnd) {
      since = null;
    }
  }

  /// After a gap nobody knows whether the crying went on.
  void reset() {
    since = null;
    _calm = 0;
    _unanswered = 0;
    _answered = false;
  }
}
