import AVFoundation
import UIKit

/// Runs this phone's half of the night. Everything happens on `queue`, never
/// on the main thread, so a frozen app can still ring.
final class Monitor {
  static let shared = Monitor()

  private let queue = DispatchQueue(label: "night_test.monitor", qos: .userInitiated)
  private lazy var audio = AudioKeeper(queue: queue)
  private var watchdog: Watchdog?
  private var timer: DispatchSourceTimer?
  private var deadMan: TimeInterval = 180
  private var backupNotification = true

  func startNursery(camera: Bool) {
    // Main thread. iOS ends camera capture when the screen locks.
    UIApplication.shared.isIdleTimerDisabled = true
    NightLog.write("nursery_started", ["camera": camera])
  }

  func startParent(appAlarm: Int, deadMan: Int, rearm: Int, backupNotification: Bool) {
    queue.async { [self] in
      NightLog.write(
        "parent_started",
        [
          "appAlarm": appAlarm, "deadMan": deadMan, "rearm": rearm,
          "backupNotification": backupNotification,
        ])
      self.deadMan = TimeInterval(deadMan)
      self.backupNotification = backupNotification
      watchdog = Watchdog(
        appAlarmAfter: TimeInterval(appAlarm),
        rearmEvery: TimeInterval(rearm),
        now: monotonicSeconds())
      audio.start()
      // Armed before the first heartbeat, so a failed start also rings.
      onBeat()
      let timer = DispatchSource.makeTimerSource(queue: queue)
      timer.schedule(deadline: .now() + 1, repeating: 1)
      timer.setEventHandler { [weak self] in self?.tick() }
      timer.resume()
      self.timer = timer
    }
  }

  func stop() {
    UIApplication.shared.isIdleTimerDisabled = false
    queue.async { [self] in
      timer?.cancel()
      timer = nil
      if watchdog != nil { audio.stop() }
      watchdog = nil
      DeadManAlarm.cancel()
      NightLog.write("stopped")
    }
  }

  func beat() {
    queue.async(execute: onBeat)
  }

  /// The parent is awake and knows. Alarms arm again at the next beat.
  func silence() {
    queue.async { [self] in
      audio.ring(false)
      DeadManAlarm.cancel()
      watchdog?.disarmed()
      NightLog.write("alarm_silenced", ["cause": "parent"])
    }
  }

  func testAlarm() {
    DeadManAlarm.arm(seconds: 5, withNotification: true)
  }

  func scheduleFault(_ kind: String, after seconds: Int) {
    NightLog.write("fault_planned", ["kind": kind, "after": seconds])
    queue.asyncAfter(wallDeadline: .now() + .seconds(seconds)) {
      NightLog.write("fault", ["kind": kind])
      switch kind {
      case "kill": kill(getpid(), SIGKILL)
      case "freeze": DispatchQueue.main.async { while true { sleep(60) } }
      default: break
      }
    }
  }

  private func onBeat() {
    guard watchdog != nil else { return }
    if audio.isRinging {
      audio.ring(false)
      // Whatever the system alarm is doing, it is out of date now.
      watchdog?.disarmed()
      NightLog.write("alarm_silenced", ["cause": "contact_restored"])
    }
    if watchdog?.beat(now: monotonicSeconds()) == true {
      DeadManAlarm.arm(seconds: deadMan, withNotification: backupNotification)
    }
  }

  private func tick() {
    audio.keepRunning()
    guard let silence = watchdog?.tick(now: monotonicSeconds()) else { return }
    NightLog.write("app_alarm", ["silenceMs": Int(silence * 1000)])
    audio.ring(true)
    DeadManAlarm.notify(id: "app-alarm", after: 1)
  }
}
