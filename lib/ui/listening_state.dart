/// What a phone can honestly say about the nursery right now.
///
/// "All is well" and "I don't know" must never look alike:
///
/// | State | Looks like |
/// | --- | --- |
/// | [listening] | A full pink circle on black |
/// | [loud] | The circle swells to coral, past the edges |
/// | [checking] | A broken yellow ring and a countdown |
/// | [notListening] | The whole screen yellow, and no circle |
///
/// Yellow means contact is lost and nothing else. A warning that leaves the
/// sound working, such as a pulled charger, keeps the pink circle.
enum ListeningState { listening, loud, checking, notListening }

/// The nursery reports every 5 seconds, so this is two reports missed.
const checkingAfter = Duration(seconds: 10);

/// Works out the state from how long ago the nursery was last heard from.
///
/// Null means never. There is no other way to claim that a phone is listening.
ListeningState listeningState({
  required Duration? sinceContact,
  required Duration alarmAfter,
  bool loud = false,
}) {
  if (sinceContact == null || sinceContact >= alarmAfter) {
    return ListeningState.notListening;
  }
  if (sinceContact > checkingAfter) return ListeningState.checking;
  return loud ? ListeningState.loud : ListeningState.listening;
}
