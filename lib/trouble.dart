/// Why something could not be done, when the person can do something about it.
/// The screens turn each one into what is wrong and what to do next.
enum Trouble {
  /// This phone is on no Wi-Fi, so the other phone can't find it.
  noWifi,

  /// The microphone or the camera could not be opened. Usually another app, or
  /// a call, is using it.
  capture,

  /// The nursery phone didn't give this phone what it asked for.
  nursery,

  /// Anything else. Starting afresh is all that can be suggested.
  unknown,
}

class TroubleException implements Exception {
  const TroubleException(this.trouble, [this.cause]);

  final Trouble trouble;
  final Object? cause;

  @override
  String toString() => '${trouble.name}: $cause';
}

Trouble troubleOf(Object error) =>
    error is TroubleException ? error.trouble : Trouble.unknown;
