import Foundation

/// Decides when the app itself must ring, and when to postpone the backup
/// alarm. Mirrors Watchdog.kt.
struct Watchdog {
  let appAlarmAfter: TimeInterval
  let rearmEvery: TimeInterval
  private var lastBeat: TimeInterval
  private var lastArm: TimeInterval?
  private var alarmed = false

  init(appAlarmAfter: TimeInterval, rearmEvery: TimeInterval, now: TimeInterval) {
    self.appAlarmAfter = appAlarmAfter
    self.rearmEvery = rearmEvery
    lastBeat = now
  }

  /// True if the backup alarm should be postponed now.
  mutating func beat(now: TimeInterval) -> Bool {
    lastBeat = now
    alarmed = false
    if let lastArm, now - lastArm < rearmEvery { return false }
    lastArm = now
    return true
  }

  /// Seconds of silence if the app must start ringing now, else nil.
  mutating func tick(now: TimeInterval) -> TimeInterval? {
    let silence = now - lastBeat
    if alarmed || silence < appAlarmAfter { return nil }
    alarmed = true
    return silence
  }

  /// The backup alarm was cancelled, so the next beat must set a new one.
  mutating func disarmed() {
    lastArm = nil
  }
}
